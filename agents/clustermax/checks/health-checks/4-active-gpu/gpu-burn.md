---
id: health-checks.4-active-gpu.gpu-burn
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "4. Active: GPU Diagnostics and Performance"
  item: "GPU load validation"
  evaluator_check: "gpu-burn / gpu-fryer"
criteria: [monitoring.health-checks.active]
probe: probes/health-checks/4-active-gpu/gpu-burn.sh
coverage:
  fleet-observability:
    status: covered
    where: "apps/05-health-checks.yaml check gpu-burn (parameter gpuBurn, off by default)"
    issue: ""
---

# GPU load validation

## What the evaluator looks for

`gpu-burn / gpu-fryer` (ClusterMAX expectations/health-checks, 4. Active: GPU Diagnostics and Performance)

## Our pass definition

apps/05-health-checks.yaml check gpu-burn (parameter gpuBurn, off by default)

## Notes

Off by default; community image.
