#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.4-active-gpu.dcgm-diag-r3
job=$(k -n "$MONITORING_NS" get cm gpu-healthcheck-runner -o jsonpath='{.data.job-dcgm-diag\.yaml}' 2>/dev/null)
[ -n "$job" ] || fail "$id" "ConfigMap gpu-healthcheck-runner has no job-dcgm-diag.yaml"
level=$(printf '%s' "$job" | grep -o 'dcgmi diag -r [0-9]' | head -1)
[ "$level" = "dcgmi diag -r 3" ] || [ "$level" = "dcgmi diag -r 4" ] || fail "$id" "diag level is '$level', ClusterMAX expects -r 3"
pass "$id" "runner carries '$level'"
