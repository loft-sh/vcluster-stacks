---
id: monitoring.2-resource-integration.kubernetes-exporters
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "2. Resource Management Integration"
  item: "Kubernetes integration with kube-state-metrics, node-exporter, dcgm-exporter and cAdvisor"
  evaluator_check: "kubectl get pods -n monitoring -l app=dcgm-exporter"
criteria: [monitoring.monitoring.realtime]
probe: probes/monitoring/2-resource-integration/kubernetes-exporters.sh
coverage:
  fleet-observability:
    status: covered
    where: "apps/03-kube-prometheus-stack.yaml; dcgm-exporter stays in gpu-operator and is scraped by its ServiceMonitor"
    issue: ""
---

# Kubernetes integration with kube-state-metrics, node-exporter, dcgm-exporter and cAdvisor

## What the evaluator looks for

`kubectl get pods -n monitoring -l app=dcgm-exporter` (ClusterMAX expectations/monitoring, 2. Resource Management Integration)

## Our pass definition

apps/03-kube-prometheus-stack.yaml; dcgm-exporter stays in gpu-operator and is scraped by its ServiceMonitor

## Notes

The evaluator's example looks for dcgm-exporter in monitoring; ours is in gpu-operator. The README says so.
