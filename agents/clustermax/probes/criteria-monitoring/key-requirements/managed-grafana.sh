#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=criteria-monitoring.key-requirements.managed-grafana
g=$(pods_ready "$MONITORING_NS" app.kubernetes.io/name=grafana); [ "${g%%/*}" -gt 0 ] 2>/dev/null || fail "$id" "Grafana not ready ($g)"
k -n "$MONITORING_NS" get cm fleet-observability-dashboard-clustermax >/dev/null 2>&1 || fail "$id" "ClusterMAX dashboard ConfigMap missing"
pass "$id" "tenant Grafana ready ($g) with the ClusterMAX dashboard provisioned"
