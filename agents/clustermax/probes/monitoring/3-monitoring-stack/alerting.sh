#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.3-monitoring-stack.alerting
a=$(pods_ready "$MONITORING_NS" app.kubernetes.io/name=alertmanager); [ "${a%%/*}" -gt 0 ] 2>/dev/null || fail "$id" "Alertmanager not ready ($a)"
k -n "$MONITORING_NS" get prometheusrule fleet-observability-gpu >/dev/null 2>&1 || fail "$id" "PrometheusRule fleet-observability-gpu missing"
pass "$id" "per-cluster Alertmanager ($a) and GPU rule group present; fleet-level rules missing (partial, ENGAPPS-1158)"
