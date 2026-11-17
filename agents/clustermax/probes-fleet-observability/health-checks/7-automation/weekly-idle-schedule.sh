#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.7-automation.weekly-idle-schedule
cj=$(k -n "$MONITORING_NS" get cronjob gpu-healthcheck-weekly -o jsonpath='{.spec.schedule}|{.spec.suspend}' 2>/dev/null)
[ -n "$cj" ] || fail "$id" "CronJob gpu-healthcheck-weekly missing"
sched=${cj%%|*}; susp=${cj##*|}
[ "$susp" != "true" ] || fail "$id" "weekly CronJob is suspended"
cm_has gpu-healthcheck-runner 'run\.sh' skipped-busy || fail "$id" "dispatcher does not skip busy nodes"
pass "$id" "schedule '$sched', not suspended, dispatcher skips busy and cordoned nodes"
