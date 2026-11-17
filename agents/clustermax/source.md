# Source snapshot

ClusterMAX by SemiAnalysis, rankings version 3.0 (September 2026) current at snapshot time.
Read on 2026-11-17. The criteria index page renders client-side and could not be fetched as
text; the dimensions below are the ones this tree covers so far.

| Page | URL | In tree |
| --- | --- | --- |
| Criteria: Monitoring | https://www.clustermax.ai/criteria/monitoring | `criteria/monitoring.md`, `checks/criteria-monitoring/` |
| Criteria: Reliability | https://www.clustermax.ai/criteria/reliability | `criteria/reliability.md` (maps to checks) |
| Expectations: Health Checks | https://www.clustermax.ai/expectations/health-checks | `checks/health-checks/` (sections 1 to 8) |
| Expectations: Monitoring | https://www.clustermax.ai/expectations/monitoring | `checks/monitoring/` (sections 1 to 8) |
| Expectations: Kubernetes, Slurm | https://www.clustermax.ai/expectations | not yet mirrored |

Re-snapshot: fetch each page, diff the item list against the check files, and run
`skills/add-clustermax-check.md` for every new or changed item. Bump `clustermax.version` on
changed checks only.
