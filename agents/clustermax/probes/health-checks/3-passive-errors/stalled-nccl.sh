#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.3-passive-errors.stalled-nccl
rule_exists GpuPossiblyStalled || fail "$id" "alert GpuPossiblyStalled missing"
pass "$id" "heuristic alert GpuPossiblyStalled present (partial)"
