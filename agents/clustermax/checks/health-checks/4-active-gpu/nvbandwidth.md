---
id: health-checks.4-active-gpu.nvbandwidth
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "4. Active: GPU Diagnostics and Performance"
  item: "Host-to-device and device-to-host bandwidth for PCIe validation"
  evaluator_check: "nvbandwidth"
criteria: [monitoring.health-checks.active]
probe: probes/health-checks/4-active-gpu/nvbandwidth.sh
coverage:
  fleet-observability:
    status: covered
    where: "apps/05-health-checks.yaml check nvbandwidth (parameter nvbandwidth, off by default)"
    issue: "ENGAPPS-1162"
---

# Host-to-device and device-to-host bandwidth for PCIe validation

## What the evaluator looks for

`nvbandwidth` (ClusterMAX expectations/health-checks, 4. Active: GPU Diagnostics and Performance)

## Our pass definition

apps/05-health-checks.yaml check nvbandwidth (parameter nvbandwidth, off by default). The
dispatcher runs one Job per idle GPU node that requests the node's whole GPU capacity and runs
`nvbandwidth -t host_to_device_memcpy_ce device_to_host_memcpy_ce`. The node passes when the
binary exits 0, the output has no `ERROR` line, and it has a `SUM <testcase> <GB/s>` line for both
testcases. Exit 0 alone is not enough: nvbandwidth exits 0 after a waived testcase
(`Waived <name>: reason`) and after a mid-run error (`ERROR: ...`), read from NVIDIA/nvbandwidth
`nvbandwidth.cpp` and `output.cpp` on 2026-11-17.
Result: node label `fleet-observability.vcluster.com/healthcheck-nvbandwidth`, ConfigMap
`gpu-healthcheck-nvbandwidth-<node>` in `monitoring`, and the Job's status. The probe checks the
CronJob `gpu-healthcheck-nvbandwidth` exists and reports whether the weekly run includes it.

## Notes

Off by default (`nvbandwidth: "false"` on the GPU Stack and the App); the weekly CronJob only
runs it when the switch is on. Single-node check: host-to-device and device-to-host copy-engine
copies on each GPU, no device-to-device or NVLink testcases. NVIDIA publishes no nvbandwidth
image, so the default `nvbandwidthImage` is the community build `ghcr.io/slapshin/nvbw:cuda-12.8.1`
(nvidia/cuda 12.8.1 devel, NVIDIA/nvbandwidth built from source), which needs driver 570 or
newer; operators with their own build set the image parameter. Linear: ENGAPPS-1162, item 2.
