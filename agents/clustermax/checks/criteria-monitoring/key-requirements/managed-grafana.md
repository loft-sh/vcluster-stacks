---
id: criteria-monitoring.key-requirements.managed-grafana
clustermax:
  version: "3.0"
  page: criteria/monitoring
  section: "Key Requirements without an expectations item"
  item: "Out-of-the-box detailed managed Grafana"
  evaluator_check: ""
criteria: [monitoring.profiling.grafana]
probe: probes/criteria-monitoring/key-requirements/managed-grafana.sh
coverage:
  fleet-observability:
    status: covered
    where: "tenant Grafana from apps/03-kube-prometheus-stack.yaml (Editors) with the ClusterMAX dashboard; fleet Grafana from the host Stack"
    issue: ""
---

# Out-of-the-box detailed managed Grafana

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX criteria/monitoring, Key Requirements without an expectations item)

## Our pass definition

tenant Grafana from apps/03-kube-prometheus-stack.yaml (Editors) with the ClusterMAX dashboard; fleet Grafana from the host Stack

## Notes

None.
