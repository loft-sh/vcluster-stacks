#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.4-active-gpu.gpu-burn
k -n "$MONITORING_NS" get cronjob gpu-healthcheck-gpu-burn >/dev/null 2>&1 || fail "$id" "CronJob gpu-healthcheck-gpu-burn missing"
weekly=$(k -n "$MONITORING_NS" get cronjob gpu-healthcheck-weekly -o jsonpath='{.spec.jobTemplate.spec.template.spec.containers[0].command}' 2>/dev/null)
case "$weekly" in *gpu-burn*) pass "$id" "gpu-burn is in the weekly run";; *) pass "$id" "gpu-burn CronJob present but not in the weekly run (gpuBurn off, the default)";; esac
