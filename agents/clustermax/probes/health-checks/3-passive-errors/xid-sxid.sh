#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.3-passive-errors.xid-sxid
rule_exists GpuXidError || fail "$id" "alert GpuXidError missing"
pass "$id" "XID alert present through DCGM; SXID not collected (partial)"
