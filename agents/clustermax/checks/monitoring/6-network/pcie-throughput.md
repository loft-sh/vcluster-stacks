---
id: monitoring.6-network.pcie-throughput
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "6. Network Monitoring"
  item: "PCIe throughput for host-to-GPU transfers"
  evaluator_check: "nvidia-smi --query-gpu=pcie.link.gen.current,pcie.link.width.current"
criteria: [reliability.19]
probe: probes/monitoring/6-network/pcie-throughput.sh
coverage:
  fleet-observability:
    status: covered
    where: "DCGM_FI_PROF_PCIE_RX_BYTES and TX; dashboard PCIe panels"
    issue: ""
---

# PCIe throughput for host-to-GPU transfers

## What the evaluator looks for

`nvidia-smi --query-gpu=pcie.link.gen.current,pcie.link.width.current` (ClusterMAX expectations/monitoring, 6. Network Monitoring)

## Our pass definition

DCGM_FI_PROF_PCIE_RX_BYTES and TX; dashboard PCIe panels

## Notes

Link generation and width are not shown.
