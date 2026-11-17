---
id: health-checks.8-general.integration-with-monitoring
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "8. General Expectations"
  item: "Integration with monitoring and alerting systems"
  evaluator_check: ""
criteria: [monitoring.monitoring.alerting]
probe: probes/health-checks/8-general/integration-with-monitoring.sh
coverage:
  fleet-observability:
    status: covered
    where: "apps/03-kube-prometheus-stack.yaml Alertmanager with alertWebhookUrl; health-check results as Job status, node labels and ConfigMaps"
    issue: ""
---

# Integration with monitoring and alerting systems

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/health-checks, 8. General Expectations)

## Our pass definition

apps/03-kube-prometheus-stack.yaml Alertmanager with alertWebhookUrl; health-check results as Job status, node labels and ConfigMaps

## Notes

None.
