#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.1-passive-gpu.gpu-fell-off-bus
rule_exists GpuFellOffBus || fail "$id" "alert GpuFellOffBus missing from PrometheusRules in $MONITORING_NS"
# DCGM leaves field 230 (DCGM_FI_DEV_XID_ERRORS) blank until an XID occurs and dcgm-exporter
# omits blank fields, so at idle only the windowed counter DCGM_EXP_XID_ERRORS_COUNT proves the
# XID path is scraped. Inject one (dcgmi test --inject -f 230) to see the gauge appear.
n=$(prom_query 'DCGM_FI_DEV_XID_ERRORS'); c=$(prom_query 'DCGM_EXP_XID_ERRORS_COUNT')
{ [ "$n" -gt 0 ] || [ "$c" -gt 0 ]; } 2>/dev/null || fail "$id" "no XID series at all (gauge=$n counter=$c)"
pass "$id" "alert GpuFellOffBus present; XID gauge series=$n, windowed counter series=$c"
