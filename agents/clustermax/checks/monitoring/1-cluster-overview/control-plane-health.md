---
id: monitoring.1-cluster-overview.control-plane-health
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "1. Cluster Overview"
  item: "Control plane health: API server latency, etcd, controller manager and scheduler metrics"
  evaluator_check: ""
criteria: [monitoring.monitoring.realtime]
probe: probes/monitoring/1-cluster-overview/control-plane-health.sh
coverage:
  fleet-observability:
    status: partial
    where: "collector scrapes the vCluster API server and backing store (vcluster-etcd or vcluster-kine)"
    issue: ""
---

# Control plane health: API server latency, etcd, controller manager and scheduler metrics

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/monitoring, 1. Cluster Overview)

## Our pass definition

collector scrapes the vCluster API server and backing store (vcluster-etcd or vcluster-kine)

## Notes

Inside a cluster the control plane is the vCluster pod; kube-prometheus-stack control plane targets are not applicable. The kine scrape returns 404 with embedded etcd.
