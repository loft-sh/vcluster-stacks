---
id: monitoring.2-resource-integration.gpu-node-availability
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "2. Resource Management Integration"
  item: "Real-time GPU node availability"
  evaluator_check: ""
criteria: [monitoring.monitoring.realtime]
probe: probes/monitoring/2-resource-integration/gpu-node-availability.sh
coverage:
  fleet-observability:
    status: covered
    where: "dashboard GPU nodes NotReady table; kube_node_status_capacity nvidia_com_gpu"
    issue: ""
---

# Real-time GPU node availability

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/monitoring, 2. Resource Management Integration)

## Our pass definition

dashboard GPU nodes NotReady table; kube_node_status_capacity nvidia_com_gpu

## Notes

None.
