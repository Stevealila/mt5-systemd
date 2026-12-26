#!/usr/bin/env bash
# Prepare an Ubuntu 24.04 machine for MT5, then hand it over to systemd.
# Optional: WINE_VERSION='<apt version>' ./install.sh
set -euo pipefail
source "$(dirname "$(readlink -f "$0")")/scripts/lib.sh"

die() { echo "install: $*" >&2; exit 1; }
log() { printf '\n==> %s\n' "$*"; }

[ "$(id -u)" -ne 0 ] || die "run as your normal user, not root"
. /etc/os-release
[ "$ID" = ubuntu ] && [ "$VERSION_CODENAME" = noble ] || die "only Ubuntu 24.04 is supported"
check_repo_path
check_unit_owner

log "Installing packages"
sudo dpkg --add-architecture i386
# Error-Mode=any stops here if a download fails, not hundreds of lines later.
sudo apt-get update -o APT::Update::Error-Mode=any
sudo apt-get install -y xvfb openbox x11-utils x11vnc tigervnc-viewer curl gnupg ca-certificates python3

if [ ! -f /etc/apt/sources.list.d/winehq-noble.sources ]; then
  sudo mkdir -pm755 /etc/apt/keyrings
  curl -fsSL https://dl.winehq.org/wine-builds/winehq.key \
    | sudo gpg --dearmor --yes -o /etc/apt/keyrings/winehq-archive.key
  sudo curl -fsSL -o /etc/apt/sources.list.d/winehq-noble.sources \
    https://dl.winehq.org/wine-builds/ubuntu/dists/noble/winehq-noble.sources
  sudo apt-get update -o APT::Update::Error-Mode=any
fi

if [ -n "${WINE_VERSION:-}" ]; then
  sudo apt-get install -y --install-recommends --allow-downgrades \
    "winehq-staging=$WINE_VERSION" "wine-staging=$WINE_VERSION" \
    "wine-staging-amd64=$WINE_VERSION" "wine-staging-i386:i386=$WINE_VERSION"
else
  sudo apt-get install -y --install-recommends winehq-staging
fi

# A running stack shares the Wine folder, so stop it first.
sc stop mt5-wineserver.service 2>/dev/null || true

tmp="$(mktemp -d)"
xpid=""
cleanup() {
  wineserver -k 2>/dev/null || true
  [ -z "$xpid" ] || kill "$xpid" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT

log "Starting a temporary display"
export DISPLAY=:77 WINEDLLOVERRIDES="mscoree,mshtml=d"
Xvfb "$DISPLAY" -screen 0 1280x1024x16 -nolisten tcp >/dev/null 2>&1 &
xpid=$!
wait_display || die "temporary display did not start"
kill -0 "$xpid" 2>/dev/null || die "display $DISPLAY is already in use"

# Run a Wine installer to completion. Never kill it early.
wine_step() {
  local seconds="$1" marker="$2"; shift 2
  timeout "$seconds" wine "$@" >"$tmp/wine.log" 2>&1 || true
  wineserver -w 2>/dev/null || true
  [ -e "$marker" ] || { cat "$tmp/wine.log" >&2; die "missing: $marker"; }
}

if [ ! -f "$WINEPREFIX/system.reg" ]; then
  log "Creating the Wine folder"
  wine_step 300 "$WINEPREFIX/system.reg" wineboot --init
  wine winecfg -v=win11 >/dev/null 2>&1 || true
fi
wine reg add 'HKCU\Software\Wine\Drivers' /v Audio /d '' /f >/dev/null 2>&1 || true

if [ ! -f "$BASE_MT5/terminal64.exe" ]; then
  log "Installing MetaTrader 5"
  curl -fsSL -o "$tmp/mt5setup.exe" \
    https://download.mql5.com/cdn/web/metaquotes.software.corp/mt5/mt5setup.exe
  # MT5 may stay open after installing, so the timeout ends the wait.
  timeout 300 wine "$tmp/mt5setup.exe" /auto >"$tmp/wine.log" 2>&1 || true
  [ -f "$BASE_MT5/terminal64.exe" ] || { cat "$tmp/wine.log" >&2; die "MT5 install failed"; }
fi

if has_bridge; then
  py_dir="$WINEPREFIX/drive_c/Program Files/Python312"
  if [ ! -f "$py_dir/python.exe" ]; then
    log "Installing Windows Python"
    curl -fsSL -o "$tmp/python.exe" \
      https://www.python.org/ftp/python/3.12.10/python-3.12.10-amd64.exe
    wine_step 300 "$py_dir/python.exe" "$tmp/python.exe" /quiet InstallAllUsers=1 \
      PrependPath=0 Include_test=0 Include_launcher=0 'TargetDir=C:\Program Files\Python312'
  fi
  log "Installing the bridge packages"
  wine_step 300 "$py_dir/Lib/site-packages/MetaTrader5/__init__.py" \
    "$WIN_PYTHON" -m pip install 'numpy<2' MetaTrader5
fi

cleanup
trap - EXIT
unset DISPLAY

log "Setting up systemd"
"$REPO_DIR/mt5ctl" install
# Linger keeps the services running when you are logged out.
[ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" = yes ] ||
  sudo loginctl enable-linger "$USER"
"$REPO_DIR/mt5ctl" start

log "Done. Add your first account with: ./mt5ctl add <name>"