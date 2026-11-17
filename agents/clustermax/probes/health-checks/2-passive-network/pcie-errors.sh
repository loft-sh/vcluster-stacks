#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.2-passive-network.pcie-errors
rule_exists GpuPcieReplays || fail "$id" "alert GpuPcieReplays missing"
n=$(prom_query 'DCGM_FI_DEV_PCIE_REPLAY_COUNTER'); [ "$n" -gt 0 ] 2>/dev/null || fail "$id" "DCGM_FI_DEV_PCIE_REPLAY_COUNTER has no series"
pass "$id" "alert GpuPcieReplays present; replay counter series=$n"
