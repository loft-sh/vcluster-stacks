---
id: monitoring.4-hardware.temperatures
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "4. Hardware Monitoring"
  item: "Temperatures for CPU, RAM, NIC, transceivers and other components"
  evaluator_check: "sensors; nvidia-smi --query-gpu=temperature.gpu,temperature.memory; ethtool -m"
criteria: [reliability.7, reliability.16]
probe: probes/monitoring/4-hardware/temperatures.sh
coverage:
  fleet-observability:
    status: partial
    where: "DCGM GPU and memory temperature panels and alerts"
    issue: ""
---

# Temperatures for CPU, RAM, NIC, transceivers and other components

## What the evaluator looks for

`sensors; nvidia-smi --query-gpu=temperature.gpu,temperature.memory; ethtool -m` (ClusterMAX expectations/monitoring, 4. Hardware Monitoring)

## Our pass definition

DCGM GPU and memory temperature panels and alerts

## Notes

CPU, RAM, NIC and transceiver temperatures are not collected (node-exporter hwmon may expose some).
