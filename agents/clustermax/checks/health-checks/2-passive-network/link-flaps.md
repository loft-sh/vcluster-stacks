---
id: health-checks.2-passive-network.link-flaps
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "2. Passive: Network and Hardware Monitoring"
  item: "Ethernet and InfiniBand link flaps"
  evaluator_check: "ethtool, ibdiagnet, ibportstate, ibstat"
criteria: [monitoring.health-checks.passive, reliability.3, reliability.6]
probe: probes/health-checks/2-passive-network/link-flaps.sh
coverage:
  fleet-observability:
    status: gap
    where: ""
    issue: "ENGAPPS-1224"
---

# Ethernet and InfiniBand link flaps

## What the evaluator looks for

`ethtool, ibdiagnet, ibportstate, ibstat` (ClusterMAX expectations/health-checks, 2. Passive: Network and Hardware Monitoring)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

node-exporter may already expose carrier changes and InfiniBand link_downed; confirm on a GPU node, then add panel and alert.
