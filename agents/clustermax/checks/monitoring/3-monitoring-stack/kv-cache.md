---
id: monitoring.3-monitoring-stack.kv-cache
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "3. Monitoring Stack"
  item: "KV cache usage for serving autoscaling (gpu_cache_usage_perc)"
  evaluator_check: ""
criteria: []
probe: manual
coverage:
  fleet-observability:
    status: out-of-scope
    where: ""
    issue: ""
---

# KV cache usage for serving autoscaling (gpu_cache_usage_perc)

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/monitoring, 3. Monitoring Stack)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

Inference stacks (Dynamo, KubeAI) own the serving metrics.
