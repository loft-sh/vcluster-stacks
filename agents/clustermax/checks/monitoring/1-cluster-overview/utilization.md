---
id: monitoring.1-cluster-overview.utilization
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "1. Cluster Overview"
  item: "Resource utilization (CPU, memory, disk, network) at cluster, node, namespace and pod levels"
  evaluator_check: "kubectl top nodes && kubectl top pods -A"
criteria: [monitoring.monitoring.utilization]
probe: probes/monitoring/1-cluster-overview/utilization.sh
coverage:
  fleet-observability:
    status: partial
    where: "node-exporter and cAdvisor through kube-prometheus-stack; collector host metrics on the fleet side"
    issue: "ENGAPPS-1160"
---

# Resource utilization (CPU, memory, disk, network) at cluster, node, namespace and pod levels

## What the evaluator looks for

`kubectl top nodes && kubectl top pods -A` (ClusterMAX expectations/monitoring, 1. Cluster Overview)

## Our pass definition

node-exporter and cAdvisor through kube-prometheus-stack; collector host metrics on the fleet side

## Notes

kubelet and cAdvisor scrapes fail on shared-node clusters.
