---
id: monitoring.1-cluster-overview.trends-summaries
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "1. Cluster Overview"
  item: "Trends and summaries"
  evaluator_check: ""
criteria: [monitoring.monitoring.realtime]
probe: probes/monitoring/1-cluster-overview/trends-summaries.sh
coverage:
  fleet-observability:
    status: covered
    where: "Prometheus retention 10d (tenant); fleet Prometheus on the control plane cluster"
    issue: ""
---

# Trends and summaries

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/monitoring, 1. Cluster Overview)

## Our pass definition

Prometheus retention 10d (tenant); fleet Prometheus on the control plane cluster

## Notes

None.
