---
id: health-checks.1-passive-gpu.ecc-errors
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "1. Passive: GPU Health Monitoring"
  item: "GPU and CPU memory ECC errors, SBE and DBE, volatile and aggregate"
  evaluator_check: "nvidia-smi -q -d ECC"
criteria: [monitoring.health-checks.passive, reliability.8, reliability.15]
probe: probes/health-checks/1-passive-gpu/ecc-errors.sh
coverage:
  fleet-observability:
    status: partial
    where: "apps/04-gpu-rules.yaml alerts GpuEccDoubleBitVolatile, GpuEccSingleBitRate; ClusterMAX dashboard ECC panels"
    issue: "ENGAPPS-1224"
---

# GPU and CPU memory ECC errors, SBE and DBE, volatile and aggregate

## What the evaluator looks for

`nvidia-smi -q -d ECC` (ClusterMAX expectations/health-checks, 1. Passive: GPU Health Monitoring)

## Our pass definition

apps/04-gpu-rules.yaml alerts GpuEccDoubleBitVolatile, GpuEccSingleBitRate; ClusterMAX dashboard ECC panels

## Notes

GPU volatile ECC covered. CPU memory ECC (EDAC) and aggregate counters are not collected.
