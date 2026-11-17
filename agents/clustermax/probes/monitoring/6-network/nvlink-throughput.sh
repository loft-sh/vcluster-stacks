#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.6-network.nvlink-throughput
rx=$(prom_query 'DCGM_FI_PROF_NVLINK_RX_BYTES'); [ "$rx" -ge 0 ] 2>/dev/null || fail "$id" "tenant Prometheus unreachable"
dashboard_has "NVLink RX bytes/s" || fail "$id" "dashboard lacks NVLink panels"
[ "$rx" -gt 0 ] || skip "$id" "panels present but no NVLink series on this hardware"
pass "$id" "NVLink RX series=$rx and panels present"
