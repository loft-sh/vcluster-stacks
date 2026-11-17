---
id: health-checks.2-passive-network.pcie-errors
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "2. Passive: Network and Hardware Monitoring"
  item: "PCIe errors via NVML and DCGM counters, replay and error thresholds"
  evaluator_check: "nvidia-smi -q -d PAGE_RETIREMENT,PCIE / DCGM error injection"
criteria: [monitoring.health-checks.passive, reliability.5, reliability.19]
probe: probes/health-checks/2-passive-network/pcie-errors.sh
coverage:
  fleet-observability:
    status: covered
    where: "apps/04-gpu-rules.yaml alert GpuPcieReplays; dashboard panel PCIe replays per 10m"
    issue: ""
---

# PCIe errors via NVML and DCGM counters, replay and error thresholds

## What the evaluator looks for

`nvidia-smi -q -d PAGE_RETIREMENT,PCIE / DCGM error injection` (ClusterMAX expectations/health-checks, 2. Passive: Network and Hardware Monitoring)

## Our pass definition

apps/04-gpu-rules.yaml alert GpuPcieReplays; dashboard panel PCIe replays per 10m

## Notes

Threshold is 10 replays per 10 minutes. AER rates (see monitoring 4-hardware/pcie-aer) are not collected.
