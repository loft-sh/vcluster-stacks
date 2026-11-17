#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=criteria-monitoring.key-requirements.performance-tracking
for f in DCGM_FI_PROF_SM_ACTIVE DCGM_FI_PROF_SM_OCCUPANCY; do n=$(prom_query "$f"); [ "$n" -gt 0 ] 2>/dev/null || fail "$id" "$f missing"; done
pass "$id" "SM activity series present; no benchmark history (partial)"
