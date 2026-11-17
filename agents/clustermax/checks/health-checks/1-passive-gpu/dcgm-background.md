---
id: health-checks.1-passive-gpu.dcgm-background
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "1. Passive: GPU Health Monitoring"
  item: "DCGM background health checks"
  evaluator_check: "dcgmi health -c -j"
criteria: [monitoring.health-checks.passive, reliability.12]
probe: probes/health-checks/1-passive-gpu/dcgm-background.sh
coverage:
  fleet-observability:
    status: partial
    where: "stacktemplate-gpu-cluster.yaml (standalone nvidia-dcgm host engine), apps/04-gpu-rules.yaml"
    issue: ""
---

# DCGM background health checks

## What the evaluator looks for

`dcgmi health -c -j` (ClusterMAX expectations/health-checks, 1. Passive: GPU Health Monitoring)

## Our pass definition

stacktemplate-gpu-cluster.yaml (standalone nvidia-dcgm host engine), apps/04-gpu-rules.yaml

## Notes

DCGM runs and dcgm-exporter feeds the alert rules; nothing calls dcgmi health -c against the host engine. Continuous background health watches were NVSentinel's job and are out of scope for this stack.
