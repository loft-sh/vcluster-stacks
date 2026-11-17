---
id: monitoring.8-general.integration-with-health-checks
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "8. General Expectations"
  item: "Integration with active and passive health check systems"
  evaluator_check: ""
criteria: [monitoring.monitoring.alerting]
probe: probes/monitoring/8-general/integration-with-health-checks.sh
coverage:
  fleet-observability:
    status: covered
    where: "GpuHealthCheckFailed alert from Job status; health-check tables on the ClusterMAX dashboard"
    issue: ""
---

# Integration with active and passive health check systems

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/monitoring, 8. General Expectations)

## Our pass definition

GpuHealthCheckFailed alert from Job status; health-check tables on the ClusterMAX dashboard

## Notes

None.
