#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.2-resource-integration.gpu-node-availability
n=$(prom_query 'kube_node_status_capacity{resource="nvidia_com_gpu"}'); [ "$n" -gt 0 ] 2>/dev/null || fail "$id" "no nvidia_com_gpu capacity series"
dashboard_has "GPU nodes NotReady" || fail "$id" "ClusterMAX dashboard lacks the GPU nodes NotReady table"
pass "$id" "GPU capacity series=$n; dashboard table present"
