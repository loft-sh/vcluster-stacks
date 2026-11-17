---
id: criteria-monitoring.key-requirements.performance-tracking
clustermax:
  version: "3.0"
  page: criteria/monitoring
  section: "Key Requirements without an expectations item"
  item: "Performance tracking"
  evaluator_check: ""
criteria: [monitoring.testing.performance]
probe: probes/criteria-monitoring/key-requirements/performance-tracking.sh
coverage:
  fleet-observability:
    status: partial
    where: "SM active, SM occupancy, tensor pipe panels; nccl bus bandwidth floor"
    issue: ""
---

# Performance tracking

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX criteria/monitoring, Key Requirements without an expectations item)

## Our pass definition

SM active, SM occupancy, tensor pipe panels; nccl bus bandwidth floor

## Notes

No history of benchmark results; needs the results exporter from ENGAPPS-1162.
