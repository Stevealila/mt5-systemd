# Shared settings and helpers. Source this file, do not run it.
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UNIT_DIR="$HOME/.config/systemd/user"
CRED_DIR="$HOME/.config/mt5-systemd"
BOOK_DIR="$REPO_DIR/books"
export WINEPREFIX="${WINEPREFIX:-$HOME/.mt5}" WINEDEBUG=-all
BASE_MT5="$WINEPREFIX/drive_c/Program Files/MetaTrader 5"
WIN_PYTHON='C:\Program Files\Python312\python.exe'

sc() { XDG_RUNTIME_DIR="/run/user/$(id -u)" systemctl --user "$@"; }

has_bridge() { [ -f "$REPO_DIR/bridge/server.py" ]; }

book_dir() { printf '%s' "$BASE_MT5-$1"; }

books() {
  local f
  for f in "$BOOK_DIR"/*.env; do
    [ -e "$f" ] && basename "$f" .env
  done
  return 0
}

valid_name() {
  [[ "${1:-}" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "use letters, numbers, _ or - for a book name" >&2; return 1; }
}

wait_display() {
  local _
  for _ in $(seq 1 50); do
    xdpyinfo >/dev/null 2>&1 && return 0
    sleep 0.2
  done
  return 1
}

check_repo_path() {
  [[ "$REPO_DIR" =~ ^[A-Za-z0-9_./-]+$ ]] || { echo "move the repo to a path without spaces or symbols" >&2; exit 1; }
}

# Never overwrite or remove another project's mt5-* units.
check_unit_owner() {
  local unit="$UNIT_DIR/mt5-wineserver.service"
  [ ! -f "$unit" ] || grep -qF "$REPO_DIR/scripts/" "$unit" || {
    echo "another MT5 setup already owns $unit, so nothing was changed" >&2
    exit 1
  }
}
