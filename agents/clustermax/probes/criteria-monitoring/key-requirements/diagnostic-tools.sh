#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=criteria-monitoring.key-requirements.diagnostic-tools
k -n "$MONITORING_NS" get cronjob gpu-healthcheck-dcgm-diag >/dev/null 2>&1 || fail "$id" "CronJob gpu-healthcheck-dcgm-diag missing"
pass "$id" "dcgmi diag runnable on demand through gpu-healthcheck-dcgm-diag"
