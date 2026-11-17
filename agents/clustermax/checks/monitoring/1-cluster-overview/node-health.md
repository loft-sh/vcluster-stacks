---
id: monitoring.1-cluster-overview.node-health
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "1. Cluster Overview"
  item: "Current node health"
  evaluator_check: "kubectl get nodes -o wide"
criteria: [monitoring.monitoring.realtime, reliability.12]
probe: probes/monitoring/1-cluster-overview/node-health.sh
coverage:
  fleet-observability:
    status: covered
    where: "apps/04-gpu-rules.yaml GpuNodeNotReady, GpuNodeCordoned; dashboard GPU nodes NotReady table"
    issue: ""
---

# Current node health

## What the evaluator looks for

`kubectl get nodes -o wide` (ClusterMAX expectations/monitoring, 1. Cluster Overview)

## Our pass definition

apps/04-gpu-rules.yaml GpuNodeNotReady, GpuNodeCordoned; dashboard GPU nodes NotReady table

## Notes

None.
