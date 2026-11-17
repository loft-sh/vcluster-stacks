#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=monitoring.1-cluster-overview.trends-summaries
ret=$(k -n "$MONITORING_NS" get prometheus -o jsonpath='{.items[0].spec.retention}' 2>/dev/null)
[ -n "$ret" ] || fail "$id" "no Prometheus object in $MONITORING_NS"
pass "$id" "tenant Prometheus retention $ret"
