#!/usr/bin/env bash
# The single root of the Wine session.
set -eu
source "$(dirname "$(readlink -f "$0")")/lib.sh"

# Start Wine's background services inside this unit, not inside a book's unit.
if [ "${1:-}" = bootstrap ]; then
  sleep 2
  wine cmd /c exit >/dev/null 2>&1 || true
  exit 0
fi

wait_display || { echo "display $DISPLAY is not ready" >&2; exit 1; }
wineserver -k >/dev/null 2>&1 || true
exec wineserver -f -p
