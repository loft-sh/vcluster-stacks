---
id: monitoring.7-resource-management.node-availability
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "7. Resource Management"
  item: "Node availability"
  evaluator_check: ""
criteria: [reliability.12]
probe: probes/monitoring/7-resource-management/node-availability.sh
coverage:
  fleet-observability:
    status: covered
    where: "dashboard GPU nodes NotReady table; GpuNodeNotReady alert"
    issue: ""
---

# Node availability

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/monitoring, 7. Resource Management)

## Our pass definition

dashboard GPU nodes NotReady table; GpuNodeNotReady alert

## Notes

None.
