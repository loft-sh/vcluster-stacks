#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.4-hardware.temperatures
g=$(prom_query 'DCGM_FI_DEV_GPU_TEMP'); m=$(prom_query 'DCGM_FI_DEV_MEMORY_TEMP')
{ [ "$g" -gt 0 ] && [ "$m" -gt 0 ]; } 2>/dev/null || fail "$id" "GPU temperature series missing (gpu=$g mem=$m)"
pass "$id" "GPU and memory temperature series present; CPU, NIC and transceiver not collected (partial)"
