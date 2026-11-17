---
id: health-checks.5-active-network.nccl-local
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "5. Active: Communication and Network Testing"
  item: "Local NCCL all-reduce for NVLink, NVSwitch and NVLS performance"
  evaluator_check: "nccl-tests all_reduce_perf"
criteria: [monitoring.health-checks.active]
probe: probes/health-checks/5-active-network/nccl-local.sh
coverage:
  fleet-observability:
    status: covered
    where: "apps/05-health-checks.yaml check nccl (all GPUs on the node, data-checked, optional bus bandwidth floor)"
    issue: ""
---

# Local NCCL all-reduce for NVLink, NVSwitch and NVLS performance

## What the evaluator looks for

`nccl-tests all_reduce_perf` (ClusterMAX expectations/health-checks, 5. Active: Communication and Network Testing)

## Our pass definition

apps/05-health-checks.yaml check nccl (all GPUs on the node, data-checked, optional bus bandwidth floor)

## Notes

None.
