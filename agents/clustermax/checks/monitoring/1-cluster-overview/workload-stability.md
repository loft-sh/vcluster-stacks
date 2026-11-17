---
id: monitoring.1-cluster-overview.workload-stability
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "1. Cluster Overview"
  item: "Workload stability: restarts, pending pods, scaling events"
  evaluator_check: ""
criteria: [monitoring.monitoring.realtime]
probe: probes/monitoring/1-cluster-overview/workload-stability.sh
coverage:
  fleet-observability:
    status: covered
    where: "kube-prometheus-stack default rules and kube-state-metrics"
    issue: ""
---

# Workload stability: restarts, pending pods, scaling events

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/monitoring, 1. Cluster Overview)

## Our pass definition

kube-prometheus-stack default rules and kube-state-metrics

## Notes

None.
