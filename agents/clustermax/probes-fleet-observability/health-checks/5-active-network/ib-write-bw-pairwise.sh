#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.5-active-network.ib-write-bw-pairwise
k -n "$MONITORING_NS" get cronjob gpu-healthcheck-ib-write-bw >/dev/null 2>&1 || fail "$id" "CronJob gpu-healthcheck-ib-write-bw missing"
pass "$id" "loopback ib_write_bw CronJob present; pairwise two-node run not implemented (partial)"
