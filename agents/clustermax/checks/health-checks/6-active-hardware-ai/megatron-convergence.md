---
id: health-checks.6-active-hardware-ai.megatron-convergence
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "6. Active: Hardware Validation and AI Workload Testing"
  item: "TFLOP/s per GPU and loss convergence"
  evaluator_check: "Megatron or TorchTitan"
criteria: [monitoring.health-checks.active, monitoring.testing.tflops]
probe: probes/health-checks/6-active-hardware-ai/megatron-convergence.sh
coverage:
  fleet-observability:
    status: gap
    where: ""
    issue: "ENGAPPS-1162"
---

# TFLOP/s per GPU and loss convergence

## What the evaluator looks for

`Megatron or TorchTitan` (ClusterMAX expectations/health-checks, 6. Active: Hardware Validation and AI Workload Testing)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

The dashboard's TFLOP/s estimate is a DCGM-derived proxy, not a training run.
