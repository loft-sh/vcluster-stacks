#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.8-general.integration-with-health-checks
rule_exists GpuHealthCheckFailed || fail "$id" "alert GpuHealthCheckFailed missing"
dashboard_has "Active health checks: failed runs" || fail "$id" "dashboard lacks the health-check tables"
pass "$id" "health-check Job status feeds the alert and the dashboard tables"
