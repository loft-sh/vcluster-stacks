---
id: health-checks.4-active-gpu.dcgm-diag-r3
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "4. Active: GPU Diagnostics and Performance"
  item: "DCGM diagnostic level 3 with extensive testing (EUD)"
  evaluator_check: "dcgmi diag -r 3"
criteria: [monitoring.health-checks.active]
probe: probes/health-checks/4-active-gpu/dcgm-diag-r3.sh
coverage:
  fleet-observability:
    status: covered
    where: "apps/05-health-checks.yaml check dcgm-diag, parameter diagLevel (default 3)"
    issue: ""
---

# DCGM diagnostic level 3 with extensive testing (EUD)

## What the evaluator looks for

`dcgmi diag -r 3` (ClusterMAX expectations/health-checks, 4. Active: GPU Diagnostics and Performance)

## Our pass definition

apps/05-health-checks.yaml check dcgm-diag, parameter diagLevel (default 3)

## Notes

None.
