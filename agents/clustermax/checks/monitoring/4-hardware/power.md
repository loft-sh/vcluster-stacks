---
id: monitoring.4-hardware.power
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "4. Hardware Monitoring"
  item: "Node-level power draw in real time"
  evaluator_check: "nvidia-smi --query-gpu=power.draw --format=csv"
criteria: [reliability.17]
probe: probes/monitoring/4-hardware/power.sh
coverage:
  fleet-observability:
    status: covered
    where: "DCGM_FI_DEV_POWER_USAGE; dashboard Power draw panel"
    issue: ""
---

# Node-level power draw in real time

## What the evaluator looks for

`nvidia-smi --query-gpu=power.draw --format=csv` (ClusterMAX expectations/monitoring, 4. Hardware Monitoring)

## Our pass definition

DCGM_FI_DEV_POWER_USAGE; dashboard Power draw panel

## Notes

GPU power only; node-level (IPMI) power is machine-layer.
