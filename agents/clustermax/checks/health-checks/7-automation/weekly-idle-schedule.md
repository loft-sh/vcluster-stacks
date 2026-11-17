---
id: health-checks.7-automation.weekly-idle-schedule
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "7. Automation"
  item: "Weekly scheduled active checks on idle nodes"
  evaluator_check: ""
criteria: [monitoring.health-checks.active]
probe: probes/health-checks/7-automation/weekly-idle-schedule.sh
coverage:
  fleet-observability:
    status: covered
    where: "apps/05-health-checks.yaml CronJob gpu-healthcheck-weekly (Sunday 03:00), dispatcher skips busy and cordoned nodes"
    issue: ""
---

# Weekly scheduled active checks on idle nodes

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/health-checks, 7. Automation)

## Our pass definition

apps/05-health-checks.yaml CronJob gpu-healthcheck-weekly (Sunday 03:00), dispatcher skips busy and cordoned nodes

## Notes

None.
