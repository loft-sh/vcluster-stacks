#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.2-passive-network.gpu-temperature
for a in GpuTemperatureHigh GpuMemoryTemperatureHigh; do rule_exists "$a" || fail "$id" "alert $a missing"; done
n=$(prom_query 'DCGM_FI_DEV_GPU_TEMP'); [ "$n" -gt 0 ] 2>/dev/null || fail "$id" "DCGM_FI_DEV_GPU_TEMP has no series"
pass "$id" "temperature alerts present; DCGM_FI_DEV_GPU_TEMP series=$n"
