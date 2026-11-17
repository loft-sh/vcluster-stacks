#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.4-hardware.power
n=$(prom_query 'DCGM_FI_DEV_POWER_USAGE'); [ "$n" -gt 0 ] 2>/dev/null || fail "$id" "DCGM_FI_DEV_POWER_USAGE missing"
dashboard_has "Power draw" || fail "$id" "dashboard lacks the Power draw panel"
pass "$id" "GPU power series=$n and panel present"
