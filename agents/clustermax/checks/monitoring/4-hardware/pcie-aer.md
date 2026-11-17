---
id: monitoring.4-hardware.pcie-aer
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "4. Hardware Monitoring"
  item: "PCIe AER rates for bus health"
  evaluator_check: ""
criteria: [reliability.5, reliability.19]
probe: probes/monitoring/4-hardware/pcie-aer.sh
coverage:
  fleet-observability:
    status: partial
    where: "DCGM_FI_DEV_PCIE_REPLAY_COUNTER alert and panel"
    issue: ""
---

# PCIe AER rates for bus health

## What the evaluator looks for

No command on the page; judged from dashboards and documentation. (ClusterMAX expectations/monitoring, 4. Hardware Monitoring)

## Our pass definition

DCGM_FI_DEV_PCIE_REPLAY_COUNTER alert and panel

## Notes

Replays only; AER log rates need dmesg or a kernel exporter.
