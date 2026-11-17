---
id: monitoring.6-network.nvlink-throughput
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "6. Network Monitoring"
  item: "NVLink/XGMI throughput for inter-GPU bandwidth"
  evaluator_check: "nvidia-smi nvlink -s"
criteria: [reliability.13]
probe: probes/monitoring/6-network/nvlink-throughput.sh
coverage:
  fleet-observability:
    status: covered
    where: "DCGM_FI_PROF_NVLINK_RX_BYTES and TX; dashboard NVLink panels"
    issue: ""
---

# NVLink/XGMI throughput for inter-GPU bandwidth

## What the evaluator looks for

`nvidia-smi nvlink -s` (ClusterMAX expectations/monitoring, 6. Network Monitoring)

## Our pass definition

DCGM_FI_PROF_NVLINK_RX_BYTES and TX; dashboard NVLink panels

## Notes

None.
