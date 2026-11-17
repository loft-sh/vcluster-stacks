---
id: monitoring.4-hardware.fan-speed
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "4. Hardware Monitoring"
  item: "Fan speed for cooling status"
  evaluator_check: "nvidia-smi --query-gpu=fan.speed --format=csv"
criteria: [reliability.20]
probe: manual
coverage:
  fleet-observability:
    status: out-of-scope
    where: ""
    issue: ""
---

# Fan speed for cooling status

## What the evaluator looks for

`nvidia-smi --query-gpu=fan.speed --format=csv` (ClusterMAX expectations/monitoring, 4. Hardware Monitoring)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

Explicitly out of scope: fan speed comes from the BMC (vMetal or NICo).
