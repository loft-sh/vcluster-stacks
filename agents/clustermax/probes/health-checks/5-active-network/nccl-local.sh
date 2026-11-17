#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.5-active-network.nccl-local
weekly=$(k -n "$MONITORING_NS" get cronjob gpu-healthcheck-weekly -o jsonpath='{.spec.jobTemplate.spec.template.spec.containers[0].command}' 2>/dev/null)
[ -n "$weekly" ] || fail "$id" "CronJob gpu-healthcheck-weekly missing"
case "$weekly" in *'"nccl"'*) pass "$id" "nccl all_reduce_perf is in the weekly run";; *) fail "$id" "nccl is not in the weekly run: $weekly";; esac
