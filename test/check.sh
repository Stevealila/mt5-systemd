#!/usr/bin/env bash
# Runs inside the test VM: check.sh running|recovery
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."
export XDG_RUNTIME_DIR="/run/user/$(id -u)"
unit=mt5-terminal@demo1.service

wait_for() {
  local end=$((SECONDS + $1)); shift
  until "$@" >/dev/null 2>&1; do
    [ "$SECONDS" -lt "$end" ] || { echo "FAIL: $*" >&2; exit 1; }
    sleep 5
  done
}

terminal_up() { pgrep -f 'MetaTrader 5-demo1.*terminal64'; }

bridge_up() {
  source books/demo1.env
  PYTHONPATH=bridge python3 - "$BRIDGE_PORT" <<'PY'
import socket, sys
from protocol import recv_msg, send_msg

with socket.create_connection(("127.0.0.1", int(sys.argv[1])), timeout=10) as s:
    send_msg(s, {"method": "ping"})
    reply, _ = recv_msg(s)
sys.exit(0 if reply["ok"] else 1)
PY
}

restarts() { systemctl --user show -p NRestarts --value "$unit"; }
restarted() { [ "$(restarts)" -gt "$before" ]; }

wait_for 180 terminal_up
wait_for 180 bridge_up

if [ "${1:-running}" = recovery ]; then
  before="$(restarts)"
  pkill -9 -f 'MetaTrader 5-demo1.*terminal64'
  wait_for 240 restarted
  wait_for 180 terminal_up
  wait_for 180 bridge_up
fi

echo "PASS: ${1:-running}"