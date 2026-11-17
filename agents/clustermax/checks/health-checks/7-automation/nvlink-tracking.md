---
id: health-checks.7-automation.nvlink-tracking
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "7. Automation"
  item: "NVLink connectivity and error tracking (critical for NVL72)"
  evaluator_check: "nvidia-smi nvlink -s"
criteria: [reliability.13]
probe: probes/health-checks/7-automation/nvlink-tracking.sh
coverage:
  fleet-observability:
    status: partial
    where: "stacktemplate-gpu-cluster.yaml DCGM fields NVLink RX/TX bytes and CRC error counters; dashboard NVLink panels"
    issue: "ENGAPPS-1224"
---

# NVLink connectivity and error tracking (critical for NVL72)

## What the evaluator looks for

`nvidia-smi nvlink -s` (ClusterMAX expectations/health-checks, 7. Automation)

## Our pass definition

stacktemplate-gpu-cluster.yaml DCGM fields NVLink RX/TX bytes and CRC error counters; dashboard NVLink panels

## Notes

No link state signal and no NVLink alert yet.
