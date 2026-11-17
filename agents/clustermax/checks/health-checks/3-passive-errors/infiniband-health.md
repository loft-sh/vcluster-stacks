---
id: health-checks.3-passive-errors.infiniband-health
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "3. Passive: Error Detection and Performance"
  item: "InfiniBand health: PKey consistency, link specs, error counters"
  evaluator_check: ""
criteria: [monitoring.health-checks.passive, reliability.10, reliability.22, reliability.23]
probe: probes/health-checks/3-passive-errors/infiniband-health.sh
coverage:
  fleet-observability:
    status: gap
    where: ""
    issue: "ENGAPPS-1224"
---

# InfiniBand health: PKey consistency, link specs, error counters

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/health-checks, 3. Passive: Error Detection and Performance)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

Error and drop counters as rates are in ENGAPPS-1224. PKey consistency and link specs have no owner yet.
