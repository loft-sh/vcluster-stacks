---
id: monitoring.3-monitoring-stack.kube-prometheus-stack
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "3. Monitoring Stack"
  item: "kube-prometheus-stack for node state, resource usage, control plane and workload performance"
  evaluator_check: "helm list -n monitoring"
criteria: [monitoring.monitoring.realtime]
probe: probes/monitoring/3-monitoring-stack/kube-prometheus-stack.sh
coverage:
  fleet-observability:
    status: covered
    where: "apps/03-kube-prometheus-stack.yaml (parameter tenantMonitoring)"
    issue: "ENGAPPS-1164"
---

# kube-prometheus-stack for node state, resource usage, control plane and workload performance

## What the evaluator looks for

`helm list -n monitoring` (ClusterMAX expectations/monitoring, 3. Monitoring Stack)

## Our pass definition

apps/03-kube-prometheus-stack.yaml (parameter tenantMonitoring)

## Notes

Collides with the Run:ai Stack's own install in monitoring.
