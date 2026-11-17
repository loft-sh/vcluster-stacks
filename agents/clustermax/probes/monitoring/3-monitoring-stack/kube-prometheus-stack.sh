#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.3-monitoring-stack.kube-prometheus-stack
p=$(pods_ready "$MONITORING_NS" app.kubernetes.io/name=prometheus); a=$(pods_ready "$MONITORING_NS" app.kubernetes.io/name=alertmanager); g=$(pods_ready "$MONITORING_NS" app.kubernetes.io/name=grafana)
for x in "$p" "$a" "$g"; do [ "${x%%/*}" -gt 0 ] 2>/dev/null || fail "$id" "not ready in $MONITORING_NS: prometheus=$p alertmanager=$a grafana=$g"; done
rel=$(k -n "$MONITORING_NS" get secret -l owner=helm -o jsonpath='{.items[*].metadata.labels.name}' 2>/dev/null | tr ' ' '\n' | sort -u | tr '\n' ' ')
pass "$id" "prometheus=$p alertmanager=$a grafana=$g; helm releases in $MONITORING_NS: $rel"
