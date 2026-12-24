#!/usr/bin/env bash
# Remove the units. --purge also deletes MT5, the Wine folder and saved logins.
# System packages stay installed.
set -euo pipefail
source "$(dirname "$(readlink -f "$0")")/scripts/lib.sh"
check_unit_owner

if [ "${1:-}" = --purge ]; then
  read -r -p "Delete $WINEPREFIX and $CRED_DIR? Type yes: " answer
  [ "$answer" = yes ] || exit 1
fi

for book in $(books); do
  sc disable --now "mt5-terminal@$book.service" "mt5-bridge@$book.service" 2>/dev/null || true
done
sc disable --now mt5-wm.service mt5-wineserver.service mt5-xvfb.service 2>/dev/null || true
rm -f "$UNIT_DIR"/mt5-{xvfb,wm,wineserver,terminal@,bridge@}.service
sc daemon-reload

if [ "${1:-}" = --purge ]; then
  rm -rf "$WINEPREFIX" "$CRED_DIR"
  rm -f "$BOOK_DIR"/*.env
fi
echo "uninstalled"
