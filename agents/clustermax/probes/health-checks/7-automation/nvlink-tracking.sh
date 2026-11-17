#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.7-automation.nvlink-tracking
rx=$(prom_query 'DCGM_FI_PROF_NVLINK_RX_BYTES'); crc=$(prom_query 'DCGM_FI_DEV_NVLINK_CRC_FLIT_ERROR_COUNT_TOTAL')
[ "$rx" -ge 0 ] 2>/dev/null || fail "$id" "tenant Prometheus unreachable"
[ "$rx" -gt 0 ] || skip "$id" "no NVLink series on this hardware (PCIe GPU?)"
pass "$id" "NVLink RX series=$rx, CRC error series=$crc; no link state or alert (partial)"
