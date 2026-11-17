---
id: health-checks.7-automation.topology-validation
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "7. Automation"
  item: "NCCL and scheduler topology validation"
  evaluator_check: "scontrol show topology / kubectl get topologies"
criteria: [reliability.11]
probe: probes/health-checks/7-automation/topology-validation.sh
coverage:
  fleet-observability:
    status: gap
    where: ""
    issue: ""
---

# NCCL and scheduler topology validation

## What the evaluator looks for

`scontrol show topology / kubectl get topologies` (ClusterMAX expectations/health-checks, 7. Automation)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

No owner. Kubernetes topology-aware, gang and bin-packing scheduling belong to the scheduler stacks.
