#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.3-monitoring-stack.dcgm
h=$(pods_ready gpu-operator app=nvidia-dcgm); e=$(pods_ready gpu-operator app=nvidia-dcgm-exporter)
{ [ "${h%%/*}" -gt 0 ] && [ "${e%%/*}" -gt 0 ]; } 2>/dev/null || fail "$id" "DCGM pods not ready: host-engine=$h exporter=$e"
missing=""
for f in DCGM_FI_PROF_SM_ACTIVE DCGM_FI_PROF_SM_OCCUPANCY DCGM_FI_DEV_ECC_SBE_VOL_TOTAL DCGM_FI_DEV_ECC_DBE_VOL_TOTAL DCGM_FI_PROF_NVLINK_RX_BYTES DCGM_FI_PROF_NVLINK_TX_BYTES DCGM_FI_DEV_PCIE_REPLAY_COUNTER DCGM_FI_PROF_PIPE_TENSOR_ACTIVE; do
  n=$(prom_query "$f"); [ "$n" -gt 0 ] 2>/dev/null || missing="$missing $f"
done
[ -z "$missing" ] || fail "$id" "ClusterMAX DCGM fields without series:$missing"
pass "$id" "host-engine=$h exporter=$e; all ClusterMAX DCGM fields have series"
