---
id: health-checks.4-active-gpu.nvbandwidth
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "4. Active: GPU Diagnostics and Performance"
  item: "Host-to-device and device-to-host bandwidth for PCIe validation"
  evaluator_check: "nvbandwidth"
criteria: [monitoring.health-checks.active]
probe: probes/health-checks/4-active-gpu/nvbandwidth.sh
coverage:
  fleet-observability:
    status: gap
    where: ""
    issue: "ENGAPPS-1162"
---

# Host-to-device and device-to-host bandwidth for PCIe validation

## What the evaluator looks for

`nvbandwidth` (ClusterMAX expectations/health-checks, 4. Active: GPU Diagnostics and Performance)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

None.
