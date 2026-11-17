#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.4-active-gpu.nvbandwidth
k -n "$MONITORING_NS" get cronjob gpu-healthcheck-nvbandwidth >/dev/null 2>&1 || fail "$id" "CronJob gpu-healthcheck-nvbandwidth missing"
weekly=$(k -n "$MONITORING_NS" get cronjob gpu-healthcheck-weekly -o jsonpath='{.spec.jobTemplate.spec.template.spec.containers[0].command}' 2>/dev/null)
case "$weekly" in *nvbandwidth*) pass "$id" "nvbandwidth is in the weekly run";; *) pass "$id" "nvbandwidth CronJob present but not in the weekly run (nvbandwidth off, the default)";; esac
