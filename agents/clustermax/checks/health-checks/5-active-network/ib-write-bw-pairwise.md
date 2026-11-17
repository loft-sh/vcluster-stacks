---
id: health-checks.5-active-network.ib-write-bw-pairwise
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "5. Active: Communication and Network Testing"
  item: "Pairwise bidirectional ib_write_bw and ib_write_latency"
  evaluator_check: "perftest ib_write_bw / ib_write_lat"
criteria: [monitoring.health-checks.active]
probe: probes/health-checks/5-active-network/ib-write-bw-pairwise.sh
coverage:
  fleet-observability:
    status: partial
    where: "apps/05-health-checks.yaml check ib-write-bw (loopback smoke test only, off by default)"
    issue: "ENGAPPS-1162"
---

# Pairwise bidirectional ib_write_bw and ib_write_latency

## What the evaluator looks for

`perftest ib_write_bw / ib_write_lat` (ClusterMAX expectations/health-checks, 5. Active: Communication and Network Testing)

## Our pass definition

apps/05-health-checks.yaml check ib-write-bw (loopback smoke test only, off by default)

## Notes

Pairwise two-node run needs a multi-node Job and node pairing.
