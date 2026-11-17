#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.8-general.integration-with-monitoring
rule_exists GpuHealthCheckFailed || fail "$id" "alert GpuHealthCheckFailed missing"
r=$(pods_ready "$MONITORING_NS" app.kubernetes.io/name=alertmanager); [ "${r%%/*}" -gt 0 ] 2>/dev/null || fail "$id" "no ready Alertmanager pod ($r)"
pass "$id" "health-check failures alert through Alertmanager ($r ready)"
