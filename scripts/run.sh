#!/usr/bin/env bash
# Run by systemd only: run.sh terminal|bridge <book>
set -euo pipefail
source "$(dirname "$(readlink -f "$0")")/lib.sh"

kind="${1:?usage: run.sh terminal|bridge <book>}"
book="${2:?usage: run.sh terminal|bridge <book>}"
valid_name "$book"
source "$BOOK_DIR/$book.env"
dir="$(book_dir "$book")"

# Is terminal64.exe alive in this unit's own cgroup?
terminal_alive() {
  local cg procs pid cmd
  cg="$(awk -F: '$1=="0"{print $3}' /proc/self/cgroup)"
  procs="/sys/fs/cgroup$cg/cgroup.procs"
  [ -r "$procs" ] || return 0   # if we cannot check, do not restart
  while read -r pid; do
    cmd="$(tr '\0' ' ' 2>/dev/null <"/proc/$pid/cmdline" || true)"
    case "$cmd" in
      *start.exe*) ;;           # Wine's wrapper does not count
      *terminal64.exe*) return 0 ;;
    esac
  done <"$procs"
  return 1
}

# Turn the Algo Trading button on. MT5 stores common.ini as UTF-16.
enable_algo() {
  [ -f "$dir/Config/common.ini" ] || return 0
  python3 - "$dir/Config/common.ini" <<'PY' || echo "warning: could not enable Algo Trading"
import pathlib, re, sys
p = pathlib.Path(sys.argv[1])
old = p.read_text(encoding="utf-16")
new = re.sub(r"\[Experts\][^\[]*", lambda m: m.group(0).replace("Enabled=0", "Enabled=1"), old, count=1)
if new != old:
    p.write_text(new, encoding="utf-16")
PY
}

wait_display || { echo "display $DISPLAY is not ready" >&2; exit 1; }

case "$kind" in
  terminal)
    args=()
    creds="$CRED_DIR/$book.cred"
    # With no saved login, MT5 starts anyway and you log in by hand.
    if [ -f "$creds" ]; then
      ini="$WINEPREFIX/drive_c/mt5_startup_$book.ini"
      (
        umask 177
        printf '[Common]\nLogin=%s\nPassword=%s\nServer=%s\nKeepPrivate=1\n[Experts]\nAllowLiveTrading=1\nEnabled=1\nAccount=0\nProfit=0\n' \
          "$(sed -n 's/^LOGIN=//p' "$creds")" \
          "$(sed -n 's/^PASSWORD=//p' "$creds")" \
          "$(sed -n 's/^SERVER=//p' "$creds")" >"$ini"
      )
      trap 'rm -f "$ini"' EXIT
      (sleep 120; rm -f "$ini") &   # remove it once MT5 has read it
      args+=("/config:C:\\mt5_startup_$book.ini")
    fi
    trap 'exit 0' INT TERM
    enable_algo

    # The wine wrapper can exit while MT5 keeps running, so watch MT5 itself.
    wine "$dir/terminal64.exe" /portable "${args[@]}" &
    deadline=$((SECONDS + 120))
    while sleep 15; do
      if terminal_alive; then
        deadline=$((SECONDS + 120))
      elif [ "$SECONDS" -ge "$deadline" ]; then
        echo "MT5 is gone, exiting so systemd restarts it" >&2
        exit 1
      fi
    done
    ;;
  bridge)
    exec wine "$WIN_PYTHON" "$(winepath -w "$REPO_DIR/bridge/server.py")" --port "$BRIDGE_PORT"
    ;;
  *)
    echo "unknown kind: $kind" >&2
    exit 2
    ;;
esac
