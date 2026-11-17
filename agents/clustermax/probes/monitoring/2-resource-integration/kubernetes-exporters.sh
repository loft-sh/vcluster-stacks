#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.2-resource-integration.kubernetes-exporters
ksm=$(pods_ready "$MONITORING_NS" app.kubernetes.io/name=kube-state-metrics); ne=$(pods_ready "$MONITORING_NS" app.kubernetes.io/name=prometheus-node-exporter); dcgm=$(pods_ready gpu-operator app=nvidia-dcgm-exporter)
for p in "$ksm" "$ne" "$dcgm"; do [ "${p%%/*}" -gt 0 ] 2>/dev/null || fail "$id" "exporter not ready: ksm=$ksm node-exporter=$ne dcgm-exporter=$dcgm"; done
sm=$(k -n gpu-operator get servicemonitor -o name 2>/dev/null); case "$sm" in *dcgm*) ;; *) fail "$id" "dcgm-exporter ServiceMonitor missing in gpu-operator";; esac
pass "$id" "ksm=$ksm node-exporter=$ne dcgm-exporter=$dcgm (in gpu-operator, scraped by ServiceMonitor)"
