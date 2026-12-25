#!/usr/bin/env bash
# Persistently configure the NX wired NIC for the DeepRobotics Lynx S10 robot LAN.
#
# Container networking is host mode, and the precompiled Airy lidar driver in
# the image is bound to host_address 10.21.33.100. The robot LAN has no DHCP:
#   host NX (this script) .... 10.21.33.100/24
#   Lynx S10 chassis ......... 10.21.33.103
#   RoboSense Airy lidar ..... 10.21.33.201
# Wi-Fi (or another NIC) keeps the default route: ipv4.never-default yes.
#
# Usage: sudo ./scripts/setup-host-network.sh [wired-interface]
set -euo pipefail

HOST_IP="${LIDAR_HOST_IP:-10.21.33.100}"
PREFIX="${LIDAR_HOST_PREFIX:-24}"
IFACE="${1:-${LIDAR_IFACE:-}}"

die() { echo "[setup-host-network] ERROR: $*" >&2; exit 1; }
log() { echo "[setup-host-network] $*"; }

[[ $# -le 1 ]] || die "usage: sudo $0 [wired-interface]"
[[ $EUID -eq 0 ]] || die "run this script with sudo: sudo $0 ${IFACE:+$IFACE}"
command -v ip >/dev/null || die "iproute2 is required"
command -v nmcli >/dev/null || die "NetworkManager (nmcli) is required"

if [[ -z "$IFACE" ]]; then
  mapfile -t candidates < <(nmcli -t -f DEVICE,TYPE device status | awk -F: '$2 == "ethernet" && $1 != "--" {print $1}')
  (( ${#candidates[@]} > 0 )) || die "no Ethernet interface found; pass it explicitly, e.g. sudo $0 eno1"
  (( ${#candidates[@]} == 1 )) || die "multiple Ethernet interfaces (${candidates[*]}); pass the wired robot interface explicitly"
  IFACE="${candidates[0]}"
fi
[[ -d "/sys/class/net/$IFACE" ]] || die "network interface '$IFACE' does not exist"

# Do not duplicate the static address on another interface. Reapplying the
# same address to the selected interface is allowed and idempotent.
while read -r other_dev other_cidr; do
  [[ "$other_dev" == "$IFACE" || "$other_dev" == "lo" ]] && continue
  if [[ "$other_cidr" == "${HOST_IP}/${PREFIX}" ]]; then
    die "address ${HOST_IP}/${PREFIX} is already assigned to $other_dev; refusing to duplicate it on $IFACE"
  fi
done < <(ip -4 -o addr show | awk '{print $2, $4}')

CONN="$(nmcli -g GENERAL.CONNECTION device show "$IFACE" | head -n1 || true)"
if [[ -z "$CONN" || "$CONN" == "--" ]]; then
  CONN="robonix-${IFACE}"
  if ! nmcli -t -f NAME connection show | grep -Fxq "$CONN"; then
    log "creating NetworkManager profile '$CONN' for $IFACE"
    nmcli connection add type ethernet ifname "$IFACE" con-name "$CONN" >/dev/null
  fi
else
  log "updating NetworkManager profile '$CONN' for $IFACE"
fi

# Static address, no gateway/DNS/default route: management Wi-Fi is unaffected.
nmcli connection modify "$CONN" \
  ipv4.method manual \
  ipv4.addresses "${HOST_IP}/${PREFIX}" \
  ipv4.never-default yes \
  ipv6.method ignore \
  connection.autoconnect yes
nmcli connection up "$CONN" >/dev/null

if ! ip -4 -o addr show dev "$IFACE" | awk '{print $4}' | grep -Fxq "${HOST_IP}/${PREFIX}"; then
  die "configuration applied but ${HOST_IP}/${PREFIX} is not present on $IFACE; check: ip -br -4 addr"
fi

log "OK: $IFACE is ${HOST_IP}/${PREFIX} (persistent; profile '$CONN', autoconnect=yes)"
ip -br -4 addr show dev "$IFACE"
log "default route: $(ip route show default | head -n1)"
log "check devices when powered: ping -c1 10.21.33.103 && ping -c1 10.21.33.201"