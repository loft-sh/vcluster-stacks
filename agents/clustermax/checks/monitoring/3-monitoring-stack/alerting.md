---
id: monitoring.3-monitoring-stack.alerting
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "3. Monitoring Stack"
  item: "Integrated alert management and notification systems"
  evaluator_check: ""
criteria: [monitoring.monitoring.alerting]
probe: probes/monitoring/3-monitoring-stack/alerting.sh
coverage:
  fleet-observability:
    status: partial
    where: "Alertmanager per cluster with alertWebhookUrl; Editor-role Grafana"
    issue: "ENGAPPS-1158"
---

# Integrated alert management and notification systems

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/monitoring, 3. Monitoring Stack)

## Our pass definition

Alertmanager per cluster with alertWebhookUrl; Editor-role Grafana

## Notes

Fleet-level rule evaluation on the control plane cluster is missing.
