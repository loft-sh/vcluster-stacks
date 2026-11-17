#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/../../lib.sh"
id=health-checks.7-automation.cordon-drain-repair
v=$(k -n "$MONITORING_NS" get cronjob gpu-healthcheck-weekly -o json 2>/dev/null | python3 -c 'import json,sys
d=json.load(sys.stdin); env={e["name"]:e.get("value") for e in d["spec"]["jobTemplate"]["spec"]["template"]["spec"]["containers"][0].get("env",[])}; print(env.get("CORDON_ON_FAILURE",""))')
[ "$v" = "true" ] || fail "$id" "CORDON_ON_FAILURE is '$v' on the weekly dispatcher"
pass "$id" "cordon after a failed active check is on; passive-fault cordon and drain are out of scope here (partial)"
