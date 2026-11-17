#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=criteria-monitoring.key-requirements.tflops-tracking
dashboard_has "TFLOP/s estimate per GPU" || fail "$id" "dashboard lacks the TFLOP/s estimate panel"
n=$(prom_query 'DCGM_FI_PROF_PIPE_TENSOR_ACTIVE'); [ "$n" -gt 0 ] 2>/dev/null || fail "$id" "DCGM_FI_PROF_PIPE_TENSOR_ACTIVE missing"
pass "$id" "TFLOP/s panel present; tensor pipe series=$n"
