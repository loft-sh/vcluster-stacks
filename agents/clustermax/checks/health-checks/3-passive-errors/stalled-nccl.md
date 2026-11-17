---
id: health-checks.3-passive-errors.stalled-nccl
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "3. Passive: Error Detection and Performance"
  item: "Stalled NCCL/RCCL job detection (GPU utilization against power draw)"
  evaluator_check: "nvidia-smi polling"
criteria: [monitoring.health-checks.passive, reliability.24]
probe: probes/health-checks/3-passive-errors/stalled-nccl.sh
coverage:
  fleet-observability:
    status: partial
    where: "apps/04-gpu-rules.yaml alert GpuPossiblyStalled (utilization high, SM and tensor pipe idle, 15m)"
    issue: ""
---

# Stalled NCCL/RCCL job detection (GPU utilization against power draw)

## What the evaluator looks for

`nvidia-smi polling` (ClusterMAX expectations/health-checks, 3. Passive: Error Detection and Performance)

## Our pass definition

apps/04-gpu-rules.yaml alert GpuPossiblyStalled (utilization high, SM and tensor pipe idle, 15m)

## Notes

Heuristic, labeled as such. Utilization-against-power variant deferred to v2 per ENGAPPS-1224.
