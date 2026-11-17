---
id: health-checks.1-passive-gpu.gpu-fell-off-bus
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "1. Passive: GPU Health Monitoring"
  item: "GPUs falling off the bus (XID 79, NVML_ERROR_GPU_IS_LOST)"
  evaluator_check: "dmesg | grep -i xid"
criteria: [monitoring.health-checks.passive, reliability.4]
probe: probes/health-checks/1-passive-gpu/gpu-fell-off-bus.sh
coverage:
  fleet-observability:
    status: covered
    where: "apps/04-gpu-rules.yaml alert GpuFellOffBus (DCGM_FI_DEV_XID_ERRORS == 79)"
    issue: ""
---

# GPUs falling off the bus (XID 79, NVML_ERROR_GPU_IS_LOST)

## What the evaluator looks for

`dmesg | grep -i xid` (ClusterMAX expectations/health-checks, 1. Passive: GPU Health Monitoring)

## Our pass definition

apps/04-gpu-rules.yaml alert GpuFellOffBus (DCGM_FI_DEV_XID_ERRORS == 79)

## Notes

On the sandbox (dcgm-exporter 4.5.3, H100 PCIe) `DCGM_FI_DEV_XID_ERRORS` has no series at idle; only `DCGM_EXP_XID_ERRORS_COUNT` (0) is exported. DCGM leaves the gauge blank until an XID happens, so the alerts should fire once a series appears. To verify: inject an XID with `dcgmi test --inject` on the host engine and confirm GpuXidError fires. If the gauge never appears on this exporter version, move the rules to the windowed counter.
