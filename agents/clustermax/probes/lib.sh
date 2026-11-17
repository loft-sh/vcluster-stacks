#!/usr/bin/env bash
# Shared helpers for ClusterMAX probes.
#
# Contract: a probe prints one JSON line {"id","status","evidence"} and exits
#   0  pass        the cluster satisfies the check
#   1  fail        the check is expected to pass for this stack and does not
#   2  skip        not applicable, not implemented, or the probe cannot tell
# KUBECONFIG must point at the cluster under test. MONITORING_NS defaults to monitoring.
set -uo pipefail
MONITORING_NS="${MONITORING_NS:-monitoring}"

emit() { printf '{"id":"%s","status":"%s","evidence":"%s"}\n' "$1" "$2" "$(printf '%s' "$3" | tr '\n' ' ' | sed 's/"/\\"/g')"; }
pass() { emit "$1" pass "$2"; exit 0; }
fail() { emit "$1" fail "$2"; exit 1; }
skip() { emit "$1" skip "$2"; exit 2; }

k() { kubectl "$@"; }

# prom_query <promql>: prints the number of result series from the tenant Prometheus, via the
# API server proxy to the first Prometheus pod in MONITORING_NS. Prints -1 when unreachable.
prom_query() {
  local pod q
  pod=$(k -n "$MONITORING_NS" get pods -l app.kubernetes.io/name=prometheus -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
  [ -n "$pod" ] || { echo -1; return; }
  q=$(python3 -c 'import sys,urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$1")
  k get --raw "/api/v1/namespaces/$MONITORING_NS/pods/$pod:9090/proxy/api/v1/query?query=$q" 2>/dev/null \
    | python3 -c 'import json,sys
try:
    d=json.load(sys.stdin); print(len(d["data"]["result"]) if d.get("status")=="success" else -1)
except Exception: print(-1)'
}

# rule_exists <alertname>: 0 when a PrometheusRule in MONITORING_NS carries the alert.
rule_exists() {
  k -n "$MONITORING_NS" get prometheusrules -o json 2>/dev/null | python3 -c 'import json,sys
want=sys.argv[1]
d=json.load(sys.stdin)
names={r.get("alert") for i in d.get("items",[]) for g in i["spec"].get("groups",[]) for r in g.get("rules",[])}
sys.exit(0 if want in names else 1)' "$1"
}

# dashboard_has <text>: 0 when a grafana_dashboard ConfigMap in MONITORING_NS contains the text.
dashboard_has() {
  # No pipe into grep -q: it exits on the first match and pipefail would report the writer's SIGPIPE.
  local body; body=$(k -n "$MONITORING_NS" get cm -l grafana_dashboard=1 -o json 2>/dev/null)
  [[ "$body" == *"$1"* ]]
}

# cm_has <configmap> <jsonpath-key> <text>: 0 when the ConfigMap data key contains the text.
cm_has() {
  local body; body=$(k -n "$MONITORING_NS" get cm "$1" -o jsonpath="{.data.$2}" 2>/dev/null)
  [[ "$body" == *"$3"* ]]
}

# pods_ready <namespace> <label-selector>: prints ready/total for matching pods.
pods_ready() {
  k -n "$1" get pods -l "$2" -o json 2>/dev/null | python3 -c 'import json,sys
d=json.load(sys.stdin); items=d.get("items",[])
ready=sum(1 for p in items if p.get("status",{}).get("phase")=="Running" and all(c.get("ready") for c in p["status"].get("containerStatuses",[])))
print(f"{ready}/{len(items)}")'
}
