---
id: monitoring.4-hardware.dmesg-promtail
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "4. Hardware Monitoring"
  item: "dmesg log capture via Promtail"
  evaluator_check: ""
criteria: [monitoring.monitoring.diagnostics]
probe: probes/monitoring/4-hardware/dmesg-promtail.sh
coverage:
  fleet-observability:
    status: gap
    where: ""
    issue: "ENGAPPS-1161"
---

# dmesg log capture via Promtail

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/monitoring, 4. Hardware Monitoring)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

Pod logs exist on the collector (collectLogs, off); dmesg and syslog are not shipped and there is no bundled log backend.
