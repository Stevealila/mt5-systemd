#!/usr/bin/env bash
# Remove the units. --purge also deletes MT5, the Wine folder and saved logins.
# System packages stay installed.
# --test only undoes the test setup. Use it if you had no Incus or QEMU before.
set -euo pipefail
source "$(dirname "$(readlink -f "$0")")/scripts/lib.sh"

# Undo the test setup: the VM, Incus, QEMU and their settings.
remove_test_setup() {
  local answer others image group
  echo "Install history for Incus and QEMU:"
  { zgrep -h -E '^(Start-Date|Commandline).*' /var/log/apt/history.log* |
    grep -B1 -E 'Commandline.*(incus|qemu)'; } || echo "  none found"
  read -r -p "Remove Incus, QEMU and all their data? Type yes: " answer
  [ "$answer" = yes ] || exit 1

  if command -v incus >/dev/null; then
    others="$(sudo incus list --all-projects -f csv -c n | grep -vx mt5-test || true)"
    [ -z "$others" ] || { echo "stopped, Incus has other machines: $others" >&2; exit 1; }

    sudo incus delete -f mt5-test 2>/dev/null || true
    for image in $(sudo incus image list -f csv -c f); do sudo incus image delete "$image"; done
    sudo incus profile device remove default eth0 2>/dev/null || true
    sudo incus profile device remove default root 2>/dev/null || true
    sudo incus network delete incusbr0 2>/dev/null || true
    sudo incus storage delete default 2>/dev/null || true
  fi

  sudo nft delete table ip ttlfix 2>/dev/null || true

  # apt lists what it will remove and asks first. Read the list.
  # Name only the packages this computer knows. Ubuntu releases differ.
  local packages
  packages="$(dpkg-query -W -f='${binary:Package} ' incus incus-base incus-client qemu-system 2>/dev/null || true)"
  sudo apt-get purge $packages
  sudo apt-get autoremove --purge

  for group in incus-admin incus; do
    if getent group "$group" >/dev/null; then sudo groupdel "$group"; fi
  done
  rm -rf "$HOME/.config/incus"
  # Incus and lxcfs can leave folders mounted, which blocks their removal.
  sudo umount -l /var/lib/incus/shmounts /var/lib/incus/guestapi /var/lib/lxcfs 2>/dev/null || true
  sudo rm -rf /root/.config/incus /var/lib/incus /var/log/incus
  sudo rmdir /var/lib/lxcfs 2>/dev/null || true

  echo "Done. Reboot to reset the network settings."
}

if [ "${1:-}" = --test ]; then
  remove_test_setup
  exit 0
fi

if [ "${1:-}" = --purge ]; then
  read -r -p "Delete $WINEPREFIX and $CRED_DIR? Type yes: " answer
  [ "$answer" = yes ] || exit 1
fi

check_unit_owner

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