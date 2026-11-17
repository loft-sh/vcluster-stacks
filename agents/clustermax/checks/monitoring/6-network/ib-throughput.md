---
id: monitoring.6-network.ib-throughput
clustermax:
  version: "3.0"
  page: expectations/monitoring
  section: "6. Network Monitoring"
  item: "InfiniBand/RoCEv2 throughput between nodes"
  evaluator_check: "ibstat && ib_write_bw"
criteria: [reliability.10]
probe: probes/monitoring/6-network/ib-throughput.sh
coverage:
  fleet-observability:
    status: gap
    where: ""
    issue: "ENGAPPS-1162"
---

# InfiniBand/RoCEv2 throughput between nodes

## What the evaluator looks for

`ibstat && ib_write_bw` (ClusterMAX expectations/monitoring, 6. Network Monitoring)

## Our pass definition

Not defined yet. Write it when the gap is picked up.

## Notes

Pairwise ib_write_bw result would feed this once a results exporter exists.
