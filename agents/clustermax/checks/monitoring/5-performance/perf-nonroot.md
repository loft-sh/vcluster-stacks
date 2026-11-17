---
id: monitoring.5-performance.perf-nonroot
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "5. Performance Monitoring"
  item: "CPU-side profiling without root (perf_event_paranoid <= 1, kptr_restrict = 0)"
  evaluator_check: "perf stat -e cycles,instructions -- sleep 0.1"
criteria: [monitoring.profiling.ncu]
probe: probes/monitoring/5-performance/perf-nonroot.sh
coverage:
  fleet-observability:
    status: gap
    where: ""
    issue: ""
---

# CPU-side profiling without root (perf_event_paranoid <= 1, kptr_restrict = 0)

## What the evaluator looks for

`perf stat -e cycles,instructions -- sleep 0.1` (ClusterMAX expectations/monitoring, 5. Performance Monitoring)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

Node sysctl, machine-layer or node image concern. No owner.
