#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.1-cluster-overview.counts
n=$(prom_query 'kube_pod_info'); m=$(prom_query 'kube_node_info')
{ [ "$n" -gt 0 ] && [ "$m" -gt 0 ]; } 2>/dev/null || fail "$id" "kube-state-metrics series missing (pods=$n nodes=$m)"
pass "$id" "kube_pod_info=$n kube_node_info=$m"
