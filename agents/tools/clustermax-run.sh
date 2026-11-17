#!/usr/bin/env bash
# Run ClusterMAX probes against a cluster and write a markdown report.
#   clustermax-run.sh --kubeconfig <path> (--suite <name> | --id <check-id> ...) [--report <file>]
# Exit 1 when any probe fails; skips do not fail the run.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); cm="$here/../clustermax"
suite=""; ids=(); report=""
while [ $# -gt 0 ]; do
  case "$1" in
    --kubeconfig) export KUBECONFIG="$2"; shift 2;;
    --suite) suite="$2"; shift 2;;
    --id) ids+=("$2"); shift 2;;
    --report) report="$2"; shift 2;;
    *) echo "unknown argument $1" >&2; exit 64;;
  esac
done
[ -n "${KUBECONFIG:-}" ] || { echo "--kubeconfig is required" >&2; exit 64; }
if [ -n "$suite" ]; then
  mapfile -t ids < <(python3 -c 'import sys,yaml; print("\n".join(yaml.safe_load(open(sys.argv[1]))["checks"]))' "$cm/suites/$suite.yaml")
fi
[ "${#ids[@]}" -gt 0 ] || { echo "no checks selected" >&2; exit 64; }

probe_for() {  # id -> probe path (or "manual")
  python3 - "$cm" "$1" <<'PY'
import re,sys,yaml
from pathlib import Path
cm, cid = Path(sys.argv[1]), sys.argv[2]
p = cm / "checks" / Path(*cid.split(".")[:-1]) / (cid.split(".")[-1] + ".md")
fm = yaml.safe_load(re.match(r"---\n(.*?)\n---\n", p.read_text(), re.S).group(1))
print(fm.get("probe", "manual"))
PY
}

ts=$(date -u +%Y-%m-%dT%H:%M:%SZ); fails=0; passes=0; skips=0; rows=()
for id in "${ids[@]}"; do
  probe=$(probe_for "$id")
  if [ "$probe" = manual ]; then rows+=("| $id | manual | not probed |"); continue; fi
  out=$("$cm/$probe" 2>&1); rc=$?
  status=$(printf '%s' "$out" | tail -1 | python3 -c 'import json,sys
try: print(json.loads(sys.stdin.read())["status"])
except Exception: print("error")')
  evidence=$(printf '%s' "$out" | tail -1 | python3 -c 'import json,sys
try: print(json.loads(sys.stdin.read())["evidence"])
except Exception: print(sys.stdin.read()[:200])')
  case "$rc" in 0) passes=$((passes+1));; 2) skips=$((skips+1));; *) fails=$((fails+1)); [ "$status" = fail ] || status="error($rc)";; esac
  printf '%-60s %-8s %s\n' "$id" "$status" "$evidence"
  rows+=("| \`$id\` | $status | $(printf '%s' "$evidence" | sed 's/|/\\|/g') |")
done
summary="pass=$passes fail=$fails skip=$skips at $ts (suite=${suite:-ids})"
echo "$summary"
if [ -n "$report" ]; then
  mkdir -p "$(dirname "$report")"
  { echo "# ClusterMAX run: ${suite:-selected ids}"; echo; echo "$summary"; echo; echo "| Check | Status | Evidence |"; echo "| --- | --- | --- |"; printf '%s\n' "${rows[@]}"; } > "$report"
  echo "report: $report"
fi
[ "$fails" -eq 0 ]
