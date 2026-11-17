#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.1-passive-gpu.ecc-errors
for a in GpuEccDoubleBitVolatile GpuEccSingleBitRate; do rule_exists "$a" || fail "$id" "alert $a missing"; done
s=$(prom_query 'DCGM_FI_DEV_ECC_SBE_VOL_TOTAL'); d=$(prom_query 'DCGM_FI_DEV_ECC_DBE_VOL_TOTAL')
{ [ "$s" -gt 0 ] && [ "$d" -gt 0 ]; } 2>/dev/null || fail "$id" "ECC series missing (sbe=$s dbe=$d)"
pass "$id" "GPU ECC alerts and series present (sbe=$s dbe=$d); CPU memory ECC not collected (partial)"
