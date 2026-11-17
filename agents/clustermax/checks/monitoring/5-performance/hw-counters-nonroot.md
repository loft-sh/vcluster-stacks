---
id: monitoring.5-performance.hw-counters-nonroot
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "5. Performance Monitoring"
  item: "GPU hardware counters without sudo (NVreg_RestrictProfilingToAdminUsers=0), verified with a live profile"
  evaluator_check: "ncu --target-processes all --metrics sm__cycles_elapsed.avg ./a.out"
criteria: [monitoring.profiling.ncu]
probe: probes/monitoring/5-performance/hw-counters-nonroot.sh
coverage:
  fleet-observability:
    status: gap
    where: ""
    issue: "ENGAPPS-1223"
---

# GPU hardware counters without sudo (NVreg_RestrictProfilingToAdminUsers=0), verified with a live profile

## What the evaluator looks for

`ncu --target-processes all --metrics sm__cycles_elapsed.avg ./a.out` (ClusterMAX expectations/monitoring, 5. Performance Monitoring)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

Switch on the GPU Stack, default on for private nodes and off for shared nodes; preinstalled drivers need the option in the image.
