---
id: criteria-monitoring.key-requirements.tflops-tracking
clustermax:
  version: "3.0"
  page: criteria/monitoring
  section: "Key Requirements without an expectations item"
  item: "TFLOPs estimation tracking"
  evaluator_check: ""
criteria: [monitoring.testing.tflops]
probe: probes/criteria-monitoring/key-requirements/tflops-tracking.sh
coverage:
  fleet-observability:
    status: covered
    where: "render-dashboards.py TFLOP/s estimate panel (DCGM_FI_PROF_PIPE_TENSOR_ACTIVE times model peak) plus a panel for models missing from the table"
    issue: ""
---

# TFLOPs estimation tracking

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX criteria/monitoring, Key Requirements without an expectations item)

## Our pass definition

render-dashboards.py TFLOP/s estimate panel (DCGM_FI_PROF_PIPE_TENSOR_ACTIVE times model peak) plus a panel for models missing from the table

## Notes

None.
