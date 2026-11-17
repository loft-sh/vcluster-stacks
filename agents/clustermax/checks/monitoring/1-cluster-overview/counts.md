---
id: monitoring.1-cluster-overview.counts
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "1. Cluster Overview"
  item: "Node, pod and workload counts"
  evaluator_check: "kubectl get nodes && kubectl get pods -A --no-headers | wc -l"
criteria: [monitoring.monitoring.realtime]
probe: probes/monitoring/1-cluster-overview/counts.sh
coverage:
  fleet-observability:
    status: covered
    where: "kube-state-metrics in monitoring (tenant); collector k8s_* metrics on the fleet Grafana"
    issue: ""
---

# Node, pod and workload counts

## What the evaluator looks for

`kubectl get nodes && kubectl get pods -A --no-headers | wc -l` (ClusterMAX expectations/monitoring, 1. Cluster Overview)

## Our pass definition

kube-state-metrics in monitoring (tenant); collector k8s_* metrics on the fleet Grafana

## Notes

None.
