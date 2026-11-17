---
id: criteria-monitoring.key-requirements.diagnostic-tools
clustermax:
  version: "3.0"
  page: criteria/monitoring
  section: "Key Requirements without an expectations item"
  item: "Diagnostic tools"
  evaluator_check: ""
criteria: [monitoring.monitoring.diagnostics]
probe: probes/criteria-monitoring/key-requirements/diagnostic-tools.sh
coverage:
  fleet-observability:
    status: covered
    where: "dcgmi diag through the health-check Jobs; ConfigMaps with the last output lines"
    issue: ""
---

# Diagnostic tools

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX criteria/monitoring, Key Requirements without an expectations item)

## Our pass definition

dcgmi diag through the health-check Jobs; ConfigMaps with the last output lines

## Notes

None.
