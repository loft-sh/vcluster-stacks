---
id: health-checks.7-automation.cordon-drain-repair
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "7. Automation"
  item: "GPU and node health detection with automated cordon, drain and repair or replacement"
  evaluator_check: "Node Problem Detector, GPUd, Draino, NVSentinel or equivalent"
criteria: [monitoring.health-checks.remediation, reliability.25]
probe: probes/health-checks/7-automation/cordon-drain-repair.sh
coverage:
  fleet-observability:
    status: partial
    where: "apps/05-health-checks.yaml cordonOnFailure (cordon after a failed active check)"
    issue: ""
---

# GPU and node health detection with automated cordon, drain and repair or replacement

## What the evaluator looks for

`Node Problem Detector, GPUd, Draino, NVSentinel or equivalent` (ClusterMAX expectations/health-checks, 7. Automation)

## Our pass definition

apps/05-health-checks.yaml cordonOnFailure (cordon after a failed active check)

## Notes

Cordon on passive faults (NVSentinel) is the NVSentinel in Cordon Mode project. Drain, repair and replace are out of scope here (vMetal).
