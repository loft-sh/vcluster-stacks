#!/usr/bin/env bash
# Static checks for the cnpg-postgres certified stack, the ones the Platform does not run:
# every manifest is a management.loft.sh/v1 object with the cnpg-postgres prefix; every task's
# templateRef exists and passes every App parameter; the operator task is inline with a fixed
# Helm release name, so kept CRDs are adopted on reinstall; App timeouts are under 30m and below the task
# timeout; outputs read a namespace a task deploys into; the template's deploy.stacks entry passes
# only declared parameters; the chart renders; no secrets are committed.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

missing=()
for tool in python3 helm; do
  command -v "$tool" >/dev/null || missing+=("$tool")
done
command -v python3 >/dev/null && { python3 -c 'import yaml' 2>/dev/null || missing+=("PyYAML (python3 -m pip install pyyaml); needed to verify the manifests parse as YAML"); }
if [[ "${#missing[@]}" -gt 0 ]]; then
  echo "cannot run: missing prerequisite(s)" >&2
  printf '  - %s\n' "${missing[@]}" >&2
  exit 2
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Check the shape the Platform bundles and serves, then write what `helm template` needs to render
# the operator chart. The server-side dry run in validate.yml checks the fields against the API.
python3 - "$root" "$work" <<'MANIFESTS'
import re
import sys
from pathlib import Path

import yaml

root, work = Path(sys.argv[1]), Path(sys.argv[2])
errors = []


def load(path):
    return yaml.safe_load((root / path).read_text())


manifests = ["stacktemplate.yaml", "virtualclustertemplate.yaml", *sorted(f"apps/{p.name}" for p in (root / "apps").glob("*.yaml"))]
for path in manifests:
    name = (load(path).get("metadata") or {}).get("name", "")
    if not name.startswith("cnpg-postgres"):
        errors.append(f"{path}: name {name!r} must start with cnpg-postgres")
    if re.search(r"(?i)(password|token|secret)\s*:\s*['\"]?[A-Za-z0-9+/=]{12,}", (root / path).read_text()):
        errors.append(f"{path}: looks like a committed credential")
    # Users apply these through the management API, and Platform bundles them from the same files.
    if load(path).get("apiVersion") != "management.loft.sh/v1":
        errors.append(f"{path}: apiVersion must be management.loft.sh/v1")

template = load("stacktemplate.yaml")
if template.get("kind") != "StackTemplate" or template["metadata"].get("name") != "cnpg-postgres":
    errors.append("stacktemplate.yaml: expected StackTemplate cnpg-postgres")
if (template["metadata"].get("annotations") or {}).get("vcluster.com/certified") != "true":
    errors.append('stacktemplate.yaml: missing annotation vcluster.com/certified: "true"')
for removed in ("inputs",):
    if removed in template["spec"]:
        errors.append(f"stacktemplate.yaml: spec.{removed} was renamed to spec.parameters")

parameters = {p["variable"] for p in template["spec"].get("parameters", [])}
apps = {}
for path in manifests[2:]:
    app = load(path)
    apps[app["metadata"]["name"]] = app


def minutes(where, duration):
    match = re.fullmatch(r"(\d+)m", str(duration))
    if not match:
        errors.append(f"{where}: timeout {duration!r} must be whole minutes, like 20m")
        return None
    return int(match.group(1))


for task in template["spec"]["tasks"]:
    where = f"stacktemplate.yaml task {task['name']}"
    if "taskTimeout" in task:
        errors.append(f"{where}: taskTimeout was renamed to timeout")
    if "template" in task["app"]:
        # Inline App: its spec is the App spec, and it takes no task parameters.
        reference = f"inline {task['name']}"
        app = {"spec": task["app"]["template"].get("spec") or {}}
        if task["app"].get("parameters"):
            errors.append(f"{where}: an inline App task takes no parameters")
    else:
        reference = task["app"]["templateRef"]["name"]
        app = apps.get(reference)
        if app is None:
            errors.append(f"{where}: references missing App {reference!r}")
            continue
    declared = {p["variable"] for p in app["spec"].get("parameters", [])}
    passed = set((task["app"].get("parameters") or {}))
    for variable in sorted(declared - passed):
        # Stack-driven AppInstances do not apply App defaults: an omitted parameter arrives empty.
        errors.append(f"{where}: does not pass App {reference} parameter {variable!r}")
    if "timeout" in app["spec"] and (minutes(f"App {reference}", app["spec"]["timeout"]) or 0) >= 30:
        errors.append(f"App {reference}: timeout must stay under the 30m Platform cap")
    for output in task.get("outputs") or []:
        source = output.get("fromSecret") or output.get("fromResource") or {}
        if source.get("namespace") != app["spec"].get("defaultNamespace"):
            errors.append(f"{where}: output {output['name']} reads namespace {source.get('namespace')!r}, which this task does not deploy into")
    for variable, value in (task["app"].get("parameters") or {}).items():
        if variable not in declared:
            errors.append(f"{where}: App {reference} does not declare parameter {variable!r}")
        for used in re.findall(r"\.Values\.(\w+)", str(value)):
            if used not in parameters:
                errors.append(f"{where}: {variable} uses .Values.{used}, which the StackTemplate does not declare")
    # The task timeout is only the Stack's deadline. Keep Helm's below it so a failed install
    # reports Helm's error instead of a bare task timeout.
    if app["spec"].get("wait") and "timeout" in app["spec"]:
        helm, deadline = minutes(f"App {reference}", app["spec"]["timeout"]), minutes(where, task.get("timeout", "10m"))
        if helm is not None and deadline is not None and helm >= deadline:
            errors.append(f"{where}: App timeout {app['spec']['timeout']} must be below task timeout {task.get('timeout', '10m')}")

vct = load("virtualclustertemplate.yaml")
release = vct["spec"]["template"]["helmRelease"]
if not (release.get("chart") or {}).get("version"):
    errors.append("virtualclustertemplate.yaml: helmRelease.chart.version must be set; Platform rewrites it to its default vCluster version")
values = release.get("values", "")
if "engnode" in values:
    errors.append("virtualclustertemplate.yaml: values reference the internal engnode pull secret")
rendered = yaml.safe_load(re.sub(r"{{[^}]*}}", "x", values))
for stack in (rendered.get("deploy") or {}).get("stacks") or []:
    where = f"virtualclustertemplate.yaml deploy.stacks {stack.get('name')}"
    if "inputs" in stack:
        errors.append(f"{where}: inputs was renamed to parameters")
    if (stack.get("templateRef") or {}).get("name") != "cnpg-postgres":
        errors.append(f"{where}: expected templateRef cnpg-postgres")
    for variable in stack.get("parameters") or {}:
        if variable not in parameters:
            errors.append(f"{where}: parameter {variable!r} is not declared by the StackTemplate")

published = {o["fromTask"]["task"] + "." + o["fromTask"]["output"] for o in template["spec"].get("publishedOutputs") or []}
declared_outputs = {t["name"] + "." + o["name"] for t in template["spec"]["tasks"] for o in t.get("outputs") or []}
for missing in sorted(published - declared_outputs):
    errors.append(f"stacktemplate.yaml: publishedOutputs names undeclared task output {missing}")
for output in (o for t in template["spec"]["tasks"] for o in t.get("outputs") or []):
    if "fromSecret" not in output:
        errors.append(f"stacktemplate.yaml: output {output['name']} must come from a Secret so it stays sensitive")

# The operator's CRDs survive uninstall (helm.sh/resource-policy: keep). Only a fixed release name
# lets a later install under another StackInstance name adopt them, and only inline tasks have one.
operator = next((t for t in template["spec"]["tasks"] if t["name"] == "operator"), None)
operator_spec = (((operator or {}).get("app") or {}).get("template") or {}).get("spec") or {}
if operator_spec.get("releaseName") != "cnpg-operator" or operator_spec.get("defaultNamespace") != "cnpg-system":
    errors.append("stacktemplate.yaml task operator: must be an inline App with releaseName cnpg-operator in cnpg-system")
chart = operator_spec.get("config", {}).get("chart") or {"name": "?", "repoURL": "?", "version": "?"}
(work / "chart").write_text("\n".join([chart["name"], chart["repoURL"], chart["version"]]) + "\n")

if errors:
    for error in errors:
        print(f"FAIL {error}", file=sys.stderr)
    sys.exit(1)
MANIFESTS
echo "ok manifests"

{ read -r chart; read -r repo; read -r version; } < "$work/chart"
if ! helm template cnpg "$chart" --repo "$repo" --version "$version" --namespace cnpg-system --kube-version 1.33.0 \
  > "$work/rendered.yaml"; then
  echo "FAIL $chart $version from $repo does not render" >&2
  exit 1
fi
grep -q '^kind: Deployment$' "$work/rendered.yaml" || {
  echo "FAIL $chart $version rendered no operator Deployment" >&2
  exit 1
}
grep -q 'name: clusters.postgresql.cnpg.io$' "$work/rendered.yaml" || {
  echo "FAIL $chart $version rendered no clusters.postgresql.cnpg.io CRD" >&2
  exit 1
}
echo "ok chart $chart $version renders"
