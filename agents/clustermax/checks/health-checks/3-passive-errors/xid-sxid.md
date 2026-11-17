---
id: health-checks.3-passive-errors.xid-sxid
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "3. Passive: Error Detection and Performance"
  item: "Uncorrectable NVIDIA XID and SXID errors"
  evaluator_check: "dmesg"
criteria: [monitoring.health-checks.passive, reliability.9, reliability.18]
probe: probes/health-checks/3-passive-errors/xid-sxid.sh
coverage:
  fleet-observability:
    status: partial
    where: "apps/04-gpu-rules.yaml alert GpuXidError; dashboard panel Last XID error"
    issue: "ENGAPPS-1224"
---

# Uncorrectable NVIDIA XID and SXID errors

## What the evaluator looks for

`dmesg` (ClusterMAX expectations/health-checks, 3. Passive: Error Detection and Performance)

## Our pass definition

apps/04-gpu-rules.yaml alert GpuXidError; dashboard panel Last XID error

## Notes

XID covered through DCGM. SXID (NVSwitch) is not collected; needs a source on NVSwitch systems or a recorded reason.
