---
id: health-checks.2-passive-network.gpu-temperature
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "2. Passive: Network and Hardware Monitoring"
  item: "GPU temperature"
  evaluator_check: "dcgmi dmon -e 150 -d 1000"
criteria: [monitoring.health-checks.passive, reliability.7, reliability.16]
probe: probes/health-checks/2-passive-network/gpu-temperature.sh
coverage:
  fleet-observability:
    status: covered
    where: "apps/04-gpu-rules.yaml alerts GpuTemperatureHigh, GpuMemoryTemperatureHigh; dashboard temperature panels"
    issue: ""
---

# GPU temperature

## What the evaluator looks for

`dcgmi dmon -e 150 -d 1000` (ClusterMAX expectations/health-checks, 2. Passive: Network and Hardware Monitoring)

## Our pass definition

apps/04-gpu-rules.yaml alerts GpuTemperatureHigh, GpuMemoryTemperatureHigh; dashboard temperature panels

## Notes

None.
