---
id: monitoring.2-resource-integration.slurm-sacct
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "2. Resource Management Integration"
  item: "Slurm integration with job stats by user and type"
  evaluator_check: "sacct -o JobID,User,Partition,AllocGRES,State,Elapsed -S now-7days"
criteria: [monitoring.slurm.sacct]
probe: manual
coverage:
  fleet-observability:
    status: out-of-scope
    where: ""
    issue: ""
---

# Slurm integration with job stats by user and type

## What the evaluator looks for

`sacct -o JobID,User,Partition,AllocGRES,State,Elapsed -S now-7days` (ClusterMAX expectations/monitoring, 2. Resource Management Integration)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

Slurm cluster type, roadmap per ENGAPPS-1163.
