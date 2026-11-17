---
id: health-checks.5-active-network.nccl-ib-only
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "5. Active: Communication and Network Testing"
  item: "Local InfiniBand all-reduce with NCCL_P2P_DISABLE=1"
  evaluator_check: "nccl-tests with NCCL_P2P_DISABLE=1"
criteria: [monitoring.health-checks.active]
probe: probes/health-checks/5-active-network/nccl-ib-only.sh
coverage:
  fleet-observability:
    status: gap
    where: ""
    issue: ""
---

# Local InfiniBand all-reduce with NCCL_P2P_DISABLE=1

## What the evaluator looks for

`nccl-tests with NCCL_P2P_DISABLE=1` (ClusterMAX expectations/health-checks, 5. Active: Communication and Network Testing)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

Not run. Could be a second nccl Job variant in apps/05-health-checks.yaml on RDMA nodes. No owner.
