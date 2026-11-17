#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.1-cluster-overview.node-health
rule_exists GpuNodeNotReady || fail "$id" "alert GpuNodeNotReady missing"
n=$(prom_query 'kube_node_status_condition{condition="Ready"}'); [ "$n" -gt 0 ] 2>/dev/null || fail "$id" "kube_node_status_condition missing"
pass "$id" "GpuNodeNotReady alert present; node condition series=$n"
