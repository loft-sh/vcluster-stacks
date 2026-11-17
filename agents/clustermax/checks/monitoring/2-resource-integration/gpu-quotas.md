---
id: monitoring.2-resource-integration.gpu-quotas
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "2. Resource Management Integration"
  item: "GPU quotas: limits and usage for users and groups"
  evaluator_check: ""
criteria: [monitoring.monitoring.utilization]
probe: probes/monitoring/2-resource-integration/gpu-quotas.sh
coverage:
  fleet-observability:
    status: gap
    where: ""
    issue: ""
---

# GPU quotas: limits and usage for users and groups

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/monitoring, 2. Resource Management Integration)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

ResourceQuota metrics exist in kube-state-metrics; no panel. No owner.
