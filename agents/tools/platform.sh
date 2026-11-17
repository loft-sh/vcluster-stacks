#!/usr/bin/env bash
# Small helpers for the sandbox Platform. Source it: `. agents/tools/platform.sh`.
# Contexts come from the environment so the file holds no environment-specific names.
#   MGMT   kube context of the Platform management API (vcluster platform connect management)
#   PROJECT project name (default: default)
: "${MGMT:?set MGMT to the management kube context}"; PROJECT="${PROJECT:-default}"
k() { kubectl --context "$MGMT" "$@"; }
stack_status() {  # <stackinstance name>
  k get stackinstances.management.loft.sh -n "p-$PROJECT" "$1" -o jsonpath='{.status.phase}{"\n"}{range .status.tasks[*]}{.name}{"\t"}{.phase}{"\t"}{.message}{"\n"}{end}'
}
stack_wait() {  # <stackinstance name> [timeout seconds, default 900]
  local t=${2:-900} start=$SECONDS
  while :; do
    phase=$(k get stackinstances.management.loft.sh -n "p-$PROJECT" "$1" -o jsonpath='{.status.phase}' 2>/dev/null)
    [ "$phase" = Healthy ] && { echo "$1 Healthy after $((SECONDS-start))s"; return 0; }
    [ $((SECONDS-start)) -ge "$t" ] && { echo "$1 is $phase after ${t}s" >&2; stack_status "$1" >&2; return 1; }
    sleep 15
  done
}
apply_stack_dir() {  # <stack dir>: applies StackTemplates, templates and Apps of a certified stack
  k apply -f "$1"/stacktemplate-*.yaml -f "$1"/virtualclustertemplate*.yaml -f "$1"/apps/
}
