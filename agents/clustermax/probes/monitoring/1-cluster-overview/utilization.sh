#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.1-cluster-overview.utilization
node=$(prom_query 'node_cpu_seconds_total'); pod=$(prom_query 'container_cpu_usage_seconds_total')
[ "$node" -gt 0 ] 2>/dev/null || fail "$id" "node-exporter series missing"
[ "$pod" -gt 0 ] 2>/dev/null || fail "$id" "cAdvisor series missing (known on shared-node clusters, ENGAPPS-1160)"
pass "$id" "node_cpu_seconds_total=$node container_cpu_usage_seconds_total=$pod"
