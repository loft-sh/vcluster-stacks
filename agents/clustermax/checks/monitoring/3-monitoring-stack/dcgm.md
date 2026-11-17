---
id: monitoring.3-monitoring-stack.dcgm
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "3. Monitoring Stack"
  item: "NVIDIA DCGM for GPU monitoring"
  evaluator_check: "dcgmi discovery -l"
criteria: [monitoring.monitoring.realtime]
probe: probes/monitoring/3-monitoring-stack/dcgm.sh
coverage:
  fleet-observability:
    status: covered
    where: "stacktemplate-gpu-cluster.yaml gpuoperator task: nvidia-dcgm host engine and dcgm-exporter with the ClusterMAX field list"
    issue: "ENGAPPS-1157"
---

# NVIDIA DCGM for GPU monitoring

## What the evaluator looks for

`dcgmi discovery -l` (ClusterMAX expectations/monitoring, 3. Monitoring Stack)

## Our pass definition

stacktemplate-gpu-cluster.yaml gpuoperator task: nvidia-dcgm host engine and dcgm-exporter with the ClusterMAX field list

## Notes

None.
