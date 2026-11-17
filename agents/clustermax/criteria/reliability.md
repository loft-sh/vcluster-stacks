# Criteria: Reliability

Source: https://www.clustermax.ai/criteria/reliability. The page lists 25 requirements without
sub-items. Anchors are `reliability.<n>`. Items with no check are business or machine-layer
concerns and say so.

| # | Requirement | Check ids or disposition |
| --- | --- | --- |
| 1 | Network stability assessment | no check; SLA and network engineering |
| 2 | MSA SLA evaluation (99%, 99.9%) | no check; contractual |
| 3 | Link flap monitoring and prevention | `health-checks.2-passive-network.link-flaps` |
| 4 | GPU falling off the bus detection | `health-checks.1-passive-gpu.gpu-fell-off-bus` |
| 5 | PCIe error monitoring | `health-checks.2-passive-network.pcie-errors`, `monitoring.4-hardware.pcie-aer` |
| 6 | Ethernet and InfiniBand event monitoring (link flaps) | `health-checks.2-passive-network.link-flaps` |
| 7 | Thermal monitoring (GPU temperature) | `health-checks.2-passive-network.gpu-temperature`, `monitoring.4-hardware.temperatures` |
| 8 | GPU and CPU memory stats (ECC error rate) | `health-checks.1-passive-gpu.ecc-errors` |
| 9 | NVIDIA XID and SXID error code detection | `health-checks.3-passive-errors.xid-sxid` |
| 10 | InfiniBand health monitoring | `health-checks.3-passive-errors.infiniband-health`, `monitoring.6-network.ib-throughput` |
| 11 | NCCL and Slurm topology health | `health-checks.7-automation.topology-validation` |
| 12 | Kubernetes node health checks | `monitoring.1-cluster-overview.node-health`, `monitoring.7-resource-management.node-availability`, `health-checks.1-passive-gpu.dcgm-background` |
| 13 | NVLink connectivity and error tracking | `health-checks.7-automation.nvlink-tracking`, `monitoring.6-network.nvlink-throughput`, `monitoring.4-hardware.nvl72` |
| 14 | Driver and core library version consistency across nodes | out of scope in the Linear project (goes with the cmax version check) |
| 15 | ECC error detection | `health-checks.1-passive-gpu.ecc-errors` |
| 16 | Temperature monitoring and throttling alerts | `health-checks.2-passive-network.gpu-temperature`, `monitoring.4-hardware.temperatures` |
| 17 | Power monitoring and utilization tracking | `monitoring.4-hardware.power` |
| 18 | NVIDIA XID/SXID error detection (through DCGM) | `health-checks.3-passive-errors.xid-sxid` |
| 19 | PCIe bus and power state health | `health-checks.2-passive-network.pcie-errors`, `monitoring.6-network.pcie-throughput` |
| 20 | IPMI exporter and fan speed monitoring | `monitoring.4-hardware.fan-speed` (out of scope, machine layer) |
| 21 | InfiniBand link status validation (ibstat) | `health-checks.3-passive-errors.infiniband-health` |
| 22 | Error counter monitoring (retries, dropped packets) | `health-checks.3-passive-errors.infiniband-health` |
| 23 | Partition Key (PKey) consistency across nodes | `health-checks.3-passive-errors.infiniband-health` |
| 24 | NCCL operation health tracking | `health-checks.3-passive-errors.stalled-nccl` |
| 25 | Automated node draining and replacement | `health-checks.7-automation.cordon-drain-repair` |
