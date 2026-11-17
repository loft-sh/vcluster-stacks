---
id: monitoring.5-performance.ncu-on-path
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "5. Performance Monitoring"
  item: "Nsight Compute (ncu) on PATH for non-root users"
  evaluator_check: "ncu --version"
criteria: [monitoring.profiling.ncu]
probe: probes/monitoring/5-performance/ncu-on-path.sh
coverage:
  fleet-observability:
    status: gap
    where: ""
    issue: "ENGAPPS-1223"
---

# Nsight Compute (ncu) on PATH for non-root users

## What the evaluator looks for

`ncu --version` (ClusterMAX expectations/monitoring, 5. Performance Monitoring)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

ncu ships in the user's CUDA container; document it.
