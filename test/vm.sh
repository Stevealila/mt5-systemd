#!/usr/bin/env bash
# Test mt5-systemd in a fresh Ubuntu 24.04 VM.
# FIX_TTL=1 ./test/vm.sh gets around networks that block shared connections.
set -euo pipefail
repo="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
vm=mt5-test
ttl_added=""

die() { echo "test: $*" >&2; exit 1; }
log() { printf '\n==> %s\n' "$*"; }
as_user() { incus exec "$vm" -- su --login ubuntu -c "$1"; }

wait_vm() {
  local _
  for _ in $(seq 1 100); do
    incus exec "$vm" -- true 2>/dev/null && return 0
    sleep 3
  done
  die "VM did not start"
}

cleanup() {
  [ -z "$ttl_added" ] || sudo nft delete table ip ttlfix
}
trap cleanup EXIT

# Give the default profile a disk and a network, if it has none.
prepare_incus() {
  local devices
  devices="$(incus profile device list default)"
  if ! grep -qx root <<<"$devices"; then
    incus storage show default >/dev/null 2>&1 || incus storage create default dir
    incus profile device add default root disk path=/ pool=default
  fi
  if ! grep -qx eth0 <<<"$devices"; then
    incus network show incusbr0 >/dev/null 2>&1 || incus network create incusbr0
    incus profile device add default eth0 nic network=incusbr0 name=eth0
  fi
}

# A reply with ttl=1 reaches this computer but expires before reaching the VM.
check_ttl() {
  local iface
  ping -c 1 -W 5 1.1.1.1 2>/dev/null | grep -q 'ttl=1 ' || return 0
  [ "${FIX_TTL:-}" = 1 ] ||
    die "your network blocks shared connections. If its rules allow it, run: FIX_TTL=1 ./test/vm.sh"
  iface="$(ip -4 route show default | awk '{print $5; exit}')"
  sudo nft add table ip ttlfix
  ttl_added=1
  sudo nft 'add chain ip ttlfix pre { type filter hook prerouting priority mangle; }'
  sudo nft add rule ip ttlfix pre iifname "$iface" ip ttl set 64
}

incus info >/dev/null 2>&1 || die "Incus is not ready. See Testing in README.md"
[ -e /dev/kvm ] || die "turn on virtualization in the BIOS"
! incus info "$vm" >/dev/null 2>&1 || die "$vm already exists. Run: incus delete -f $vm"
prepare_incus
check_ttl

log "Creating the VM"
incus launch images:ubuntu/24.04/cloud "$vm" --vm \
  -c limits.cpu=2 -c limits.memory=4GiB -d root,size=30GiB
wait_vm
incus exec "$vm" -- cloud-init status --wait || true
incus exec "$vm" -- loginctl enable-linger ubuntu
echo 'Acquire::ForceIPv4 "true";' |
  incus exec "$vm" -- tee /etc/apt/apt.conf.d/99force-ipv4 >/dev/null

log "Checking the VM's internet"
incus exec "$vm" -- curl -4 -sS -o /dev/null --max-time 20 http://archive.ubuntu.com/ubuntu/ ||
  die "the VM has no internet. See Test Problems in README.md"

log "Copying the repo"
tar -C "$repo" --exclude=./.git --exclude='./books/*.env' -c . |
  as_user 'mkdir -p ~/mt5-systemd && tar -x -C ~/mt5-systemd'

log "Installing"
as_user 'cd ~/mt5-systemd && ./install.sh'

log "Adding an account with no login"
as_user 'cd ~/mt5-systemd && echo | ./mt5ctl add demo1'

log "Test: running, then recovery after a crash"
as_user '~/mt5-systemd/test/check.sh recovery'

log "Test: starts again after a reboot"
incus restart "$vm"
wait_vm
as_user '~/mt5-systemd/test/check.sh running'

echo "All tests passed. Delete the VM with: incus delete -f $vm"