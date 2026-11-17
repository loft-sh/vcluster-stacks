#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.4-hardware.pcie-aer
n=$(prom_query 'DCGM_FI_DEV_PCIE_REPLAY_COUNTER'); [ "$n" -gt 0 ] 2>/dev/null || fail "$id" "PCIe replay counter missing"
pass "$id" "PCIe replays tracked (series=$n); AER rates not collected (partial)"
