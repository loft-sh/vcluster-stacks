#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.6-network.pcie-throughput
rx=$(prom_query 'DCGM_FI_PROF_PCIE_RX_BYTES'); [ "$rx" -gt 0 ] 2>/dev/null || fail "$id" "DCGM_FI_PROF_PCIE_RX_BYTES missing"
dashboard_has "PCIe RX bytes/s" || fail "$id" "dashboard lacks PCIe panels"
pass "$id" "PCIe RX series=$rx and panels present"
