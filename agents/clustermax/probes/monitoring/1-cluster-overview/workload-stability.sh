#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.1-cluster-overview.workload-stability
n=$(prom_query 'kube_pod_container_status_restarts_total'); [ "$n" -gt 0 ] 2>/dev/null || fail "$id" "restart counters missing"
rule_exists KubePodCrashLooping || fail "$id" "kube-prometheus-stack default rule KubePodCrashLooping missing"
pass "$id" "restart counters=$n and default workload rules present"
