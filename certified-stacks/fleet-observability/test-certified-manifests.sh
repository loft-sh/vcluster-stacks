#!/usr/bin/env bash
# Static checks for the Fleet Observability Certified Stack. The server-side dry run in
# .github/workflows/validate.yml checks the fields against the Platform API; this script checks
# the invariants the API cannot see: parameter wiring, task graph shape, timeouts, and that every
# bundled template this Stack references is called with parameters it declares.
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

python3 "$root/render-dashboards.py" --check
echo "ok dashboards match render-dashboards.py"

python3 - "$root" "$work" <<'MANIFESTS'
import json
import os
import re
import sys
from pathlib import Path

import yaml

root, work = Path(sys.argv[1]), Path(sys.argv[2])
errors = []
PREFIX = "fleet-observability"
STACKS = {"fleet-observability-host", "fleet-observability-cluster", "fleet-observability-gpu-cluster"}
PARAM_TYPES = {"string", "multiline", "boolean", "number", "password"}
SKIP_PREFIX = "fleet-observability-skip-"
# The GPU Operator task references this bundled template. Its default DCGM field list must carry
# the fields below: the GPU rules and dashboards read them.
BUNDLED_GPU_OPERATOR = "pkg/defaults/argocdtemplates/gpu/nvidia-gpu-operator.yaml"
REQUIRED_DCGM_FIELDS = {"DCGM_FI_PROF_SM_ACTIVE", "DCGM_FI_PROF_SM_OCCUPANCY", "DCGM_FI_DEV_ECC_SBE_VOL_TOTAL", "DCGM_FI_DEV_ECC_DBE_VOL_TOTAL", "DCGM_FI_PROF_NVLINK_RX_BYTES", "DCGM_FI_PROF_NVLINK_TX_BYTES", "DCGM_FI_DEV_NVLINK_ERROR_DL_CRC", "DCGM_FI_DEV_NVLINK_ERROR_DL_RECOVERY", "DCGM_FI_DEV_NVLINK_ERROR_DL_REPLAY"}

# Parameters declared by the ArgoCDApplicationTemplates vCluster Platform bundles, as of
# loft-enterprise main on 2026-10-28 (pkg/defaults/argocdtemplates). Refresh when a task starts
# passing a parameter that is not listed here.
BUNDLED = {
    "fleet-observability-prometheus": {"destinationNamespace", "prometheusStorageSize", "metricsBackendTLSSecret", "version", "repoURL", "project", "resources"},
    "fleet-observability-grafana": {"destinationNamespace", "platformHost", "grafanaAdminGroup", "grafanaCertSecret", "version", "repoURL", "project", "resources"},
    "cluster-collector": {"destinationNamespace", "project", "gatewaySecretName", "otlpCaData", "collectionInterval", "collectLogs", "bearerToken", "otelDaemonResources", "otelDeployResources"},
    "nvidia-gpu-operator": {"destinationNamespace", "project", "version", "repoURL", "releaseName", "chart", "operatorDefaultRuntime", "driverEnabled", "driverVersion", "toolkitEnabled", "devicePluginEnabled", "cdiEnabled", "migManagerEnabled", "migStrategy", "dcgmEnabled", "dcgmVersion", "dcgmExporterEnabled", "dcgmExporterVersion", "dcgmExporterServiceMonitorEnabled", "dcgmExporterEnablePodLabels", "dcgmExporterEnablePodUID", "dcgmExporterCustomMetricsEnabled", "nfdEnabled", "gfdEnabled", "nodeStatusExporterEnabled", "driverKernelModuleConfigName", "dcgmEnv"},
    "fleet-intelligence-agent": {"destinationNamespace", "project", "version", "repoURL", "releaseName", "chart", "imageRepository", "imageTag", "dcgmURL"},
}
# Namespaces the bundled collector scrapes by name. A GPU task must not move its component.
FIXED_NAMESPACES = {"nvidia-gpu-operator": "gpu-operator", "fleet-intelligence-agent": "fleet-intelligence"}


def load_all(path):
    return [d for d in yaml.safe_load_all((root / path).read_text()) if d]


def load(path):
    docs = load_all(path)
    if len(docs) != 1:
        errors.append(f"{path}: expected one document, found {len(docs)}")
    return docs[0]


def values_refs(value):
    return set(re.findall(r"\.Values\.(\w+)", str(value)))


def strip_template(text):
    # Drop lines that are only a control action ({{- if ... }}, {{- end }}), then replace every
    # remaining action with a placeholder so the YAML shape can be checked.
    lines = [l for l in text.splitlines() if not re.fullmatch(r"\s*{{-?\s*(if|else|end|range|with)\b.*}}\s*", l)]
    return re.sub(r"{{[^}]*}}", "x", "\n".join(lines))


def outputs_refs(value):
    return set(re.findall(r"\.Outputs\.(\w+)\.(\w+)", str(value)))


def template_ref_names(ref):
    # 'fleet-observability-{{ if ... }}a{{ else }}b{{ end }}' names either App a or App b.
    if "{{" not in ref:
        return [ref]
    match = re.fullmatch(r"([a-z0-9-]*){{\s*if\b[^}]*}}([a-z0-9-]*){{\s*else\s*}}([a-z0-9-]*){{\s*end\s*}}([a-z0-9-]*)", ref)
    if not match:
        errors.append(f"templateRef {ref!r} is not of the form prefix{{{{ if }}}}a{{{{ else }}}}b{{{{ end }}}}suffix")
        return []
    pre, a, b, post = match.groups()
    return [pre + a + post, pre + b + post]


def dcgm_fields(values_text):
    # Field names from a dcgm-exporter CSV block inside Helm values.
    return set(re.findall(r"^\s*(DCGM_[A-Z0-9_]+)\s*,", values_text, re.M))


def check_parameters(where, parameters):
    seen = set()
    for p in parameters or []:
        var = p.get("variable")
        if not var or "label" not in p:
            errors.append(f"{where}: every parameter needs variable and label ({p})")
            continue
        if var in seen:
            errors.append(f"{where}: parameter {var!r} declared twice")
        seen.add(var)
        if p.get("type", "string") not in PARAM_TYPES:
            errors.append(f"{where}: parameter {var!r} has unknown type {p.get('type')!r}")
        if "defaultValue" in p and not isinstance(p["defaultValue"], str):
            errors.append(f"{where}: parameter {var!r} defaultValue must be a string")
        if p.get("type") == "boolean" and p.get("defaultValue") not in (None, "true", "false"):
            errors.append(f"{where}: boolean parameter {var!r} default must be \"true\" or \"false\"")
        if p.get("type") == "number" and "defaultValue" in p and not re.fullmatch(r"-?\d+(\.\d+)?", p["defaultValue"]):
            errors.append(f"{where}: number parameter {var!r} default {p['defaultValue']!r} is not numeric")
        if "options" in p and "defaultValue" in p and p["defaultValue"] not in p["options"]:
            errors.append(f"{where}: parameter {var!r} default is not one of its options")
        if "validation" in p and "defaultValue" in p and p["defaultValue"] and not re.fullmatch(p["validation"], p["defaultValue"]):
            errors.append(f"{where}: parameter {var!r} default does not match its validation")
    return seen


def task_minutes(where, duration):
    # Canonical Go duration with seconds: metav1.Duration normalizes on write, and a GitOps copy
    # written as 15m drifts forever.
    match = re.fullmatch(r"(?:(\d+)h)?(\d+)m0s", str(duration))
    if not match:
        errors.append(f"{where}: timeout {duration!r} must be a canonical Go duration with seconds, like 15m0s")
        return None
    return int(match.group(1) or 0) * 60 + int(match.group(2))


def app_minutes(where, duration):
    match = re.fullmatch(r"(\d+)m", str(duration))
    if not match:
        errors.append(f"{where}: App timeout {duration!r} must be whole minutes, like 25m")
        return None
    return int(match.group(1))


# Every file Platform bundles and users apply goes through the management API.
app_files = sorted(f"apps/{p.name}" for p in (root / "apps").glob("*.yaml"))
stack_files = sorted(p.name for p in root.glob("stacktemplate*.yaml"))
vct_files = sorted(p.name for p in root.glob("virtualclustertemplate*.yaml"))
example_files = sorted(f"example/{p.name}" for p in (root / "example").glob("*.yaml"))
for path in [*stack_files, *vct_files, *app_files, *example_files]:
    for doc in load_all(path):
        if doc.get("apiVersion") != "management.loft.sh/v1":
            errors.append(f"{path}: apiVersion must be management.loft.sh/v1")
        name = doc.get("metadata", {}).get("name", "")
        if not name.startswith(PREFIX) and doc.get("kind") != "StackInstance":
            errors.append(f"{path}: {doc.get('kind')} {name!r} must carry the {PREFIX}- prefix")

version = (root / "min-platform-version").read_text().strip()
if not re.fullmatch(r"\d+\.\d+\.\d+", version) or tuple(map(int, version.split("."))) < (5, 1, 0):
    errors.append(f"min-platform-version: expected a semver of 5.1.0 or later, found {version!r}")
if json.loads((root / "stack.json").read_text()).get("platformVersion") != f">={version}":
    errors.append("stack.json: platformVersion must match min-platform-version")

apps = {}
for path in app_files:
    app = load(path)
    where = path
    if app.get("kind") != "App":
        errors.append(f"{where}: expected kind App")
    if (app["metadata"].get("annotations") or {}).get("vcluster.com/certified") != "true":
        errors.append(f'{where}: missing annotation vcluster.com/certified: "true"')
    spec = app["spec"]
    if "defaultNamespace" not in spec:
        errors.append(f"{where}: defaultNamespace is required (outputs can only be read from it)")
    if spec.get("wait") and app_minutes(where, spec.get("timeout", "")) is not None and app_minutes(where, spec["timeout"]) >= 30:
        errors.append(f"{where}: App timeout must stay below the Platform per-deploy cap of 30m")
    app["_params"] = check_parameters(where, spec.get("parameters"))
    config = spec.get("config") or {}
    kinds = [k for k in ("chart", "manifests", "bash") if k in config]
    if len(kinds) != 1:
        errors.append(f"{where}: config must hold exactly one of chart, manifests or bash")
        continue
    app["_kind"] = kinds[0]
    if kinds[0] == "manifests":
        text = config["manifests"]
    elif kinds[0] == "bash":
        text = config["bash"].get("script", "")
    else:
        chart = config["chart"]
        for field in ("name", "repoURL", "version"):
            if not chart.get(field):
                errors.append(f"{where}: chart.{field} is required; chart fields are not templated")
        if "{{" in json.dumps(chart):
            errors.append(f"{where}: chart fields cannot use templates")
        text = config.get("values", "")
    for used in values_refs(text) - app["_params"] - {"__image__", "loft"}:
        errors.append(f"{where}: {kinds[0]} use .Values.{used}, which the App does not declare")
    if "__image__" in text and "{{ .Values.__image__ | quote }}" not in text and "{{ $.Values.__image__ | quote }}" not in text:
        errors.append(f"{where}: Jobs must run the Platform image through .Values.__image__")
    if "<%" in text:
        errors.append(f"{where}: contains the reserved sequence <%")
    app["_text"] = text
    apps[app["metadata"]["name"]] = app

stacks = {}
for path in stack_files:
    template = load(path)
    where = path
    name = template["metadata"].get("name")
    if template.get("kind") != "StackTemplate" or name not in STACKS:
        errors.append(f"{where}: expected one of the StackTemplates {sorted(STACKS)}, found {name!r}")
    if (template["metadata"].get("annotations") or {}).get("vcluster.com/certified") != "true":
        errors.append(f'{where}: missing annotation vcluster.com/certified: "true"')
    spec = template["spec"]
    for removed in ("inputs",):
        if removed in spec:
            errors.append(f"{where}: spec.{removed} was renamed to spec.parameters")
    parameters = check_parameters(where, spec.get("parameters"))
    tasks = spec.get("tasks") or []
    if not 1 <= len(tasks) <= 20:
        errors.append(f"{where}: a Stack supports 1 to 20 tasks")
    names = [t["name"] for t in tasks]
    if len(set(names)) != len(names):
        errors.append(f"{where}: task names must be unique")
    by_name = {t["name"]: t for t in tasks}
    outputs = {t["name"]: {o["name"] for o in t.get("outputs") or []} for t in tasks}

    # Ancestors through dependsOn, and a cycle check.
    def ancestors(task_name, seen=()):
        if task_name in seen:
            errors.append(f"{where}: dependsOn cycle through {task_name!r}")
            return set()
        result = set()
        for dep in by_name.get(task_name, {}).get("dependsOn") or []:
            if dep not in by_name:
                errors.append(f"{where} task {task_name}: dependsOn unknown task {dep!r}")
                continue
            result.add(dep)
            result |= ancestors(dep, (*seen, task_name))
        return result

    for task in tasks:
        twhere = f"{where} task {task['name']}"
        if "taskTimeout" in task:
            errors.append(f"{twhere}: taskTimeout was renamed to timeout")
        if not re.fullmatch(r"[a-z0-9]([-a-z0-9]*[a-z0-9])?", task["name"]):
            errors.append(f"{twhere}: name must be DNS-label safe")
        if outputs[task["name"]] and not re.fullmatch(r"[a-z0-9]+", task["name"]):
            errors.append(f"{twhere}: a task that declares outputs must be named with letters and digits only")
        for o in task.get("outputs") or []:
            if not re.fullmatch(r"[a-z0-9]+", o["name"]):
                errors.append(f"{twhere}: output {o['name']!r} must be letters and digits only")
            if "fromSecret" in o:
                errors.append(f"{twhere}: output {o['name']!r} reads a Secret; this Stack publishes no sensitive values")
        kinds = [k for k in ("app", "argoCDApplication") if k in task]
        if len(kinds) != 1:
            errors.append(f"{twhere}: exactly one of app or argoCDApplication")
            continue
        kind = kinds[0]
        inline = task[kind].get("template")
        ref = (task[kind].get("templateRef") or {}).get("name", "")
        if bool(inline) == bool(ref):
            errors.append(f"{twhere}: exactly one of template or templateRef")
            continue
        params = task[kind].get("parameters") or {}
        if inline and params:
            errors.append(f"{twhere}: parameters are only valid with templateRef")
        deadline = task_minutes(twhere, task.get("timeout", "10m0s"))
        upstream = ancestors(task["name"])
        for used in values_refs(ref) - parameters:
            errors.append(f"{twhere}: templateRef uses .Values.{used}, which the StackTemplate does not declare")
        if inline:
            text = json.dumps(inline)
            if kind == "argoCDApplication":
                ispec = inline.get("spec") or {}
                if not (ispec.get("destination") or {}).get("namespace") or not ispec.get("project"):
                    errors.append(f"{twhere}: an inline Argo CD task needs destination.namespace and project")
                if ".Values.loft" in text or "{{ $" in text or "{{- $" in text:
                    errors.append(f"{twhere}: inline tasks are rendered by the Stack without .Values.loft and cannot carry $ variables")
                for used in values_refs(text) - parameters:
                    errors.append(f"{twhere}: inline template uses .Values.{used}, which the StackTemplate does not declare")
            continue
        for variable, value in params.items():
            for used in values_refs(value) - parameters:
                errors.append(f"{twhere}: {variable} uses .Values.{used}, which the StackTemplate does not declare")
            for src, out in outputs_refs(value):
                if src not in upstream:
                    errors.append(f"{twhere}: {variable} reads .Outputs.{src}.{out} but {src!r} is not in dependsOn or its ancestors")
                elif out not in outputs.get(src, set()):
                    errors.append(f"{twhere}: {variable} reads .Outputs.{src}.{out}, which {src!r} does not declare")
            if re.search(r"{{-?\s*(if|eq|ne|with|range)\b[^}]*\.Outputs\.", str(value)):
                errors.append(f"{twhere}: {variable} uses .Outputs inside a condition, which the renderer does not support")
            if "<%" in str(value):
                errors.append(f"{twhere}: {variable} contains the reserved sequence <%")
        if kind == "app":
            candidates = template_ref_names(ref)
            if len(candidates) == 2:
                real, skip = candidates
                if not skip.startswith(SKIP_PREFIX):
                    errors.append(f"{twhere}: a switched templateRef must fall back to a {SKIP_PREFIX}* App")
                elif real in apps and skip in apps and apps[real]["spec"].get("defaultNamespace") != apps[skip]["spec"].get("defaultNamespace"):
                    errors.append(f"{twhere}: {skip} must deploy to the same namespace as {real}; an AppInstance keeps its release namespace when the switch flips")
            for candidate in candidates:
                app = apps.get(candidate)
                if app is None:
                    errors.append(f"{twhere}: references missing App {candidate!r}")
                    continue
                for variable in params:
                    if variable not in app["_params"]:
                        errors.append(f"{twhere}: App {candidate} does not declare parameter {variable!r}")
                if app["spec"].get("wait") and "timeout" in app["spec"]:
                    helm = app_minutes(twhere, app["spec"]["timeout"])
                    if helm is not None and deadline is not None and helm >= deadline:
                        errors.append(f"{twhere}: App {candidate} timeout {app['spec']['timeout']} must be below task timeout {task.get('timeout')}")
                    seconds = params.get("timeoutSeconds")
                    if seconds and helm is not None and int(str(seconds)) >= helm * 60:
                        errors.append(f"{twhere}: gate timeoutSeconds {seconds} must stay below the App timeout {app['spec']['timeout']}")
                for o in task.get("outputs") or []:
                    if o.get("fromResource", {}).get("namespace") != app["spec"].get("defaultNamespace"):
                        errors.append(f"{twhere}: output {o['name']!r} must read from App {candidate}'s defaultNamespace {app['spec'].get('defaultNamespace')!r}")
        else:
            declared = BUNDLED.get(ref)
            if declared is None:
                errors.append(f"{twhere}: references {ref!r}, which is not a bundled ArgoCDApplicationTemplate this Stack may use")
                continue
            for variable in params:
                if variable not in declared:
                    errors.append(f"{twhere}: bundled template {ref} does not declare parameter {variable!r}")
            if ref in FIXED_NAMESPACES and params.get("destinationNamespace") != FIXED_NAMESPACES[ref]:
                errors.append(f"{twhere}: {ref} must deploy to {FIXED_NAMESPACES[ref]!r}; the bundled collector scrapes it there")
            if ref == "cluster-collector" and params.get("collectLogs") != "false":
                errors.append(f"{twhere}: version one is metrics only; collectLogs must be \"false\"")
    for published in spec.get("publishedOutputs") or []:
        src = published["fromTask"]
        if published["name"] and not re.fullmatch(r"[a-z0-9]+", published["name"]):
            errors.append(f"{where}: published output {published['name']!r} must be letters and digits only")
        if src["output"] not in outputs.get(src["task"], set()):
            errors.append(f"{where}: published output {published['name']} reads undeclared {src['task']}.{src['output']}")
    stacks[name] = {"parameters": parameters, "required": {p["variable"] for p in spec.get("parameters") or [] if p.get("required") and "defaultValue" not in p}, "defaults": {p["variable"]: p.get("defaultValue") for p in spec.get("parameters") or []}, "tasks": tasks}

if set(stacks) != STACKS:
    errors.append(f"expected StackTemplates {sorted(STACKS)}, found {sorted(stacks)}")

# The GPU Operator task depends on the bundled template for everything it does not pass: the
# template must declare every parameter the task sets, and its default DCGM field list must carry
# the fields the GPU rules and dashboards read. Checked against a loft-enterprise checkout when
# given; CI does not set the variable.
gpu_task = next((t for t in stacks.get("fleet-observability-gpu-cluster", {}).get("tasks", []) if t["name"] == "gpuoperator"), None)
if gpu_task is None or (gpu_task.get("argoCDApplication", {}).get("templateRef") or {}).get("name") != "nvidia-gpu-operator":
    errors.append("stacktemplate-gpu-cluster.yaml task gpuoperator: must reference the bundled nvidia-gpu-operator template")
enterprise = os.environ.get("LOFT_ENTERPRISE_PATH")
if enterprise and gpu_task:
    bundled = yaml.safe_load((Path(enterprise) / BUNDLED_GPU_OPERATOR).read_text())
    declared = {p["variable"] for p in bundled["spec"]["parameters"]}
    undeclared = set(gpu_task["argoCDApplication"].get("parameters") or {}) - declared
    if undeclared:
        errors.append(f"drift: the bundled nvidia-gpu-operator template does not declare {sorted(undeclared)}, which the gpuoperator task passes")
    unlisted = BUNDLED["nvidia-gpu-operator"] - declared
    if unlisted:
        errors.append(f"drift: BUNDLED lists nvidia-gpu-operator parameters the bundled template does not declare: {sorted(unlisted)}")
    missing = REQUIRED_DCGM_FIELDS - dcgm_fields(bundled["spec"]["template"]["spec"]["source"]["helm"]["values"])
    if missing:
        errors.append(f"drift: the bundled nvidia-gpu-operator default DCGM field list lacks {sorted(missing)}")
    print("ok drift check of the gpuoperator task against", BUNDLED_GPU_OPERATOR)

# The collector task must be identical in both cluster Stacks so the GPU variant is a superset.
if {"fleet-observability-cluster", "fleet-observability-gpu-cluster"} <= set(stacks):
    plain = next(t for t in load("stacktemplate-cluster.yaml")["spec"]["tasks"] if t["name"] == "collector")
    gpu = next(t for t in load("stacktemplate-gpu-cluster.yaml")["spec"]["tasks"] if t["name"] == "collector")
    if plain != gpu:
        errors.append("stacktemplate-gpu-cluster.yaml: the collector task must match stacktemplate-cluster.yaml")


def render_switches(text, switches):
    # Evaluate the two template forms the tenant templates use for their switches:
    #   {{- if eq (toString .Values.NAME) "true" }} ... {{- else }} ... {{- end }}   (whole lines)
    #   {{ if eq (toString .Values.NAME) "true" }}x{{ end }}                        (inline)
    # with the given switch values, then replace every other action with a placeholder.
    text = re.sub(r'{{\s*if eq \(toString \.Values\.(\w+)\) "true"\s*}}([^{]*){{\s*end\s*}}',
                  lambda m: m.group(2) if switches.get(m.group(1)) else "", text)
    out, keep, stack = [], True, []
    for line in text.splitlines():
        m = re.fullmatch(r'\s*{{-?\s*if eq \(toString \.Values\.(\w+)\) "true"\s*-?}}\s*', line)
        if m:
            stack.append(keep); keep = keep and bool(switches.get(m.group(1))); continue
        if re.fullmatch(r"\s*{{-?\s*(if|range|with)\b.*}}\s*", line):
            # Some other control action (the provider-backed example compares two parameters):
            # keep both branches, as the shape check only needs valid YAML.
            stack.append(keep); continue
        if re.fullmatch(r"\s*{{-?\s*else\s*-?}}\s*", line):
            keep = stack[-1] and not keep; continue
        if re.fullmatch(r"\s*{{-?\s*end\s*-?}}\s*", line):
            keep = stack.pop(); continue
        if keep:
            out.append(line)
    return re.sub(r"{{[^}]*}}", "x", "\n".join(out))


def check_vct(path, bundled):
    vct = load(path)
    where = path
    if vct.get("kind") != "VirtualClusterTemplate":
        errors.append(f"{where}: expected kind VirtualClusterTemplate")
        return
    if bundled and vct["spec"].get("owner"):
        errors.append(f"{where}: catalog templates must not set a fixed owner")
    parameters = check_parameters(where, vct["spec"].get("parameters"))
    template = vct["spec"]["template"]
    labels = (template.get("instanceTemplate") or {}).get("metadata", {}).get("labels") or {}
    if labels.get("loft.sh/stacks-sync") != "true":
        errors.append(f"{where}: instanceTemplate must carry loft.sh/stacks-sync: \"true\"")
    release = template["helmRelease"]
    chart_version = (release.get("chart") or {}).get("version", "")
    if not chart_version:
        errors.append(f"{where}: helmRelease.chart.version must be set; Platform rewrites it to its default vCluster version")
    elif not re.fullmatch(r"0\.(3[8-9]|[4-9]\d)\..*|[1-9]\d*\..*", chart_version):
        errors.append(f"{where}: helmRelease.chart.version {chart_version!r} is older than 0.38; integrations.observability needs 0.38 or later")
    values = release.get("values", "")
    for used in values_refs(values) - parameters:
        errors.append(f"{where}: values use .Values.{used}, which the template does not declare")
    switch_names = sorted(set(re.findall(r'toString \.Values\.(\w+)\) "true"', values)))
    for s in switch_names:
        if s not in parameters:
            errors.append(f"{where}: switch {s!r} is not a declared parameter")
    combos = [dict(zip(switch_names, bits)) for bits in __import__("itertools").product([False, True], repeat=len(switch_names))]
    for switches in combos:
        label = ", ".join(f"{k}={'on' if v else 'off'}" for k, v in switches.items()) or "no switches"
        try:
            rendered = yaml.safe_load(render_switches(values, switches))
        except yaml.YAMLError as exc:
            errors.append(f"{where} ({label}): values do not parse: {exc}")
            continue
        observability = (rendered.get("integrations") or {}).get("observability") or {}
        if observability.get("enabled") is not True or not observability.get("connector"):
            errors.append(f"{where} ({label}): integrations.observability must be enabled with a connector so Platform delivers the metrics-writer Secret")
        argo = (rendered.get("integrations") or {}).get("argoCD") or {}
        if argo.get("enabled") is not True or not argo.get("connector"):
            errors.append(f"{where} ({label}): integrations.argoCD must be enabled with a connector; every task is an Argo CD Application")
        deploy_stacks = (rendered.get("deploy") or {}).get("stacks") or []
        if len(deploy_stacks) != 1:
            errors.append(f"{where} ({label}): expected exactly one deploy.stacks entry")
        for stack in deploy_stacks:
            swhere = f"{where} ({label}) deploy.stacks {stack.get('name')}"
            ref = (stack.get("templateRef") or {}).get("name")
            if ref not in stacks:
                errors.append(f"{swhere}: templateRef {ref!r} is not one of this Stack's StackTemplates")
                continue
            expected = "fleet-observability-gpu-cluster" if switches.get("gpu") else ("fleet-observability-cluster" if "gpu" in switches else ref)
            if ref != expected:
                errors.append(f"{swhere}: expected templateRef {expected!r} with these switches, found {ref!r}")
            for variable, value in (stack.get("parameters") or {}).items():
                if variable not in stacks[ref]["parameters"]:
                    errors.append(f"{swhere}: parameter {variable!r} is not declared by {ref}")
                elif not bundled and str(value) == str(stacks[ref]["defaults"].get(variable)):
                    errors.append(f"{swhere}: parameter {variable!r} repeats the Stack default {value!r}; drop it so the default keeps propagating")
            for variable in stacks[ref]["required"] - set(stack.get("parameters") or {}):
                errors.append(f"{swhere}: required parameter {variable!r} of {ref} has no default and is not passed")
        private = bool((rendered.get("privateNodes") or {}).get("enabled"))
        has_dns = bool(((rendered.get("networking") or {}).get("resolveDNS")))
        if "privateNodes" in switches:
            if private != switches["privateNodes"]:
                errors.append(f"{where} ({label}): privateNodes.enabled must follow the switch")
            if has_dns == private:
                errors.append(f"{where} ({label}): the shared-node DNS mapping must be present exactly when privateNodes is off")
        elif bundled:
            # The bundled template is the three-block minimum an operator pastes into their own
            # templates: shared nodes, the DNS mapping for a ClusterIP connector, no node plumbing,
            # and no Stack parameters, so Stack defaults keep propagating to every cluster.
            if private:
                errors.append(f"{where}: the bundled template must be a shared-node cluster; private-nodes plumbing belongs in the examples")
            if not has_dns:
                errors.append(f"{where}: the bundled template must carry the shared-node DNS mapping")
            for stack in deploy_stacks:
                if stack.get("parameters"):
                    errors.append(f"{where} ({label}): the bundled template must not pass Stack parameters (they pin the instance and block default propagation)")
    if bundled and switch_names != ["gpu"]:
        errors.append(f"{where}: the bundled template must offer exactly the gpu switch, found {switch_names}")


for path in vct_files:
    check_vct(path, bundled=True)
for path in example_files:
    for doc in load_all(path):
        where = path
        if doc.get("kind") == "VirtualClusterTemplate":
            check_vct(path, bundled=False)
        elif doc.get("kind") == "StackInstance":
            spec = doc["spec"]
            if not (spec.get("owner") or {}).get("user") and not (spec.get("owner") or {}).get("team"):
                errors.append(f"{where}: StackInstance needs an owner; App tasks deploy as the owner")
            ref = spec.get("templateRef", {}).get("name")
            if ref not in stacks:
                errors.append(f"{where}: templateRef {ref!r} is not one of this Stack's StackTemplates")
                continue
            if not doc["metadata"].get("namespace", "").startswith("p-"):
                errors.append(f"{where}: StackInstances live in a project namespace (p-<project>)")
            destination = spec.get("destination") or {}
            if ref == "fleet-observability-host" and "cluster" not in destination:
                errors.append(f"{where}: the host Stack targets a control plane cluster (destination.cluster)")
            if ref != "fleet-observability-host" and "virtualCluster" not in destination:
                errors.append(f"{where}: the cluster Stacks target a cluster (destination.virtualCluster)")
            for variable, value in (spec.get("parameters") or {}).items():
                if variable not in stacks[ref]["parameters"]:
                    errors.append(f"{where}: parameter {variable!r} is not declared by {ref}")
                if not isinstance(value, str):
                    errors.append(f"{where}: parameter {variable!r} must be a string")
            for variable in stacks[ref]["required"] - set(spec.get("parameters") or {}):
                errors.append(f"{where}: required parameter {variable!r} of {ref} has no default and is not passed")
        elif doc.get("kind") != "NodeProfile":
            errors.append(f"{where}: unexpected kind {doc.get('kind')!r} in example/")

# Write what the Helm render below needs: each App's manifests as a chart with its parameter
# defaults as values, plus the value sets the Stacks actually pass.
renders = []
for stack_name, path in (("host", "stacktemplate-host.yaml"), ("gpu", "stacktemplate-gpu-cluster.yaml")):
    # A parameter passed straight through ('{{ .Values.x }}') renders with the StackTemplate's
    # default, as on an install that sets nothing; any other template becomes a placeholder.
    stack_defaults = {p["variable"]: p.get("defaultValue", "") for p in load(path)["spec"].get("parameters") or []}
    for task in load(path)["spec"]["tasks"]:
        if "app" not in task or not task["app"].get("templateRef"):
            continue
        for name in template_ref_names(task["app"]["templateRef"]["name"]):
            app = apps.get(name)
            if app is None or app["_kind"] != "manifests":
                continue
            values = {p["variable"]: p.get("defaultValue", "") for p in app["spec"].get("parameters") or []}
            values["__image__"] = "ghcr.io/loft-sh/vcluster-platform:test"
            for k, v in (task["app"].get("parameters") or {}).items():
                plain = re.fullmatch(r"{{\s*\.Values\.(\w+)(\s*\|\s*toString)?\s*}}", str(v))
                if plain and plain.group(1) in stack_defaults:
                    values[k] = stack_defaults[plain.group(1)]
                else:
                    values[k] = re.sub(r"{{[^}]*}}", "x", str(v)) if "{{" in str(v) else str(v)
            if "platformHost" in values:
                values["platformHost"] = "https://platform.example.com"
            renders.append({"app": name, "task": f"{stack_name}/{task['name']}", "manifests": app["_text"], "values": values, "namespace": app["spec"]["defaultNamespace"]})
(work / "renders.json").write_text(json.dumps(renders))

if errors:
    for error in errors:
        print(f"FAIL {error}", file=sys.stderr)
    sys.exit(1)
MANIFESTS
echo "ok manifests"

# Render every App the way Platform does: as a Helm chart whose only template is the App's
# manifests, with the values the Stack passes. This catches Go template errors and YAML that
# does not parse, which the server-side dry run of the App object itself never sees.
python3 - "$work" <<'CHARTS'
import json
import sys
from pathlib import Path

import yaml

work = Path(sys.argv[1])
for i, render in enumerate(json.loads((work / "renders.json").read_text())):
    chart = work / f"chart-{i}"
    (chart / "templates").mkdir(parents=True)
    (chart / "Chart.yaml").write_text(f"apiVersion: v2\nname: app\nversion: 0.0.0\n")
    (chart / "templates" / "manifests.yaml").write_text(render["manifests"] + "\n")
    (chart / "values.yaml").write_text(yaml.safe_dump(render["values"]))
    (chart / "meta").write_text(f"{render['app']} {render['task']} {render['namespace']}\n")
CHARTS
for chart in "$work"/chart-*/; do
  read -r app task namespace < "$chart/meta"
  if ! helm template "$app" "$chart" --namespace "$namespace" > "$chart/rendered.yaml" 2> "$chart/stderr"; then
    echo "FAIL App $app as task $task does not render:" >&2
    cat "$chart/stderr" >&2
    exit 1
  fi
  python3 - "$chart/rendered.yaml" "$app" "$task" "$root" <<'RENDERED'
import importlib.util
import sys
import yaml
docs = [d for d in yaml.safe_load_all(open(sys.argv[1])) if d]
kinds = [d.get("kind") for d in docs]
if sys.argv[2] in ("fleet-observability-connector", "fleet-observability-gpu-gate") and "Job" not in kinds:
    print(f"FAIL App {sys.argv[2]} as task {sys.argv[3]} rendered no Job", file=sys.stderr)
    sys.exit(1)
if sys.argv[2].startswith("fleet-observability-skip-") and kinds != ["ConfigMap"] * len(kinds):
    print(f"FAIL App {sys.argv[2]} must render ConfigMaps only, found {kinds}", file=sys.stderr)
    sys.exit(1)
if sys.argv[2] == "fleet-observability-gpu-rules":
    rules = [d for d in docs if d.get("kind") == "PrometheusRule"]
    dashboards = [d for d in docs if d.get("kind") == "ConfigMap" and (d["metadata"].get("labels") or {}).get("grafana_dashboard") == "1"]
    if len(rules) != 1 or len(dashboards) != 1:
        print(f"FAIL App {sys.argv[2]} must render one PrometheusRule and one dashboard ConfigMap", file=sys.stderr)
        sys.exit(1)
    import json as _json
    for r in rules[0]["spec"]["groups"][0]["rules"]:
        for k, v in (r.get("annotations") or {}).items():
            if "{{ $" in v and "}}" not in v:
                print(f"FAIL rule {r['alert']}: unbalanced template in annotation {k}", file=sys.stderr); sys.exit(1)
    missing = [r for r in rules[0]["spec"]["groups"][0]["rules"] if r.get("alert") == "GpuDcgmMetricMissing"]
    required = ("DCGM_FI_DEV_ECC_SBE_VOL_TOTAL", "DCGM_FI_DEV_ECC_DBE_VOL_TOTAL", "DCGM_FI_DEV_PCIE_REPLAY_COUNTER", "DCGM_FI_DEV_GPU_TEMP", "DCGM_FI_DEV_MEMORY_TEMP", "DCGM_FI_DEV_ROW_REMAP_FAILURE", "DCGM_FI_DEV_GPU_UTIL", "DCGM_FI_PROF_PIPE_TENSOR_ACTIVE", "DCGM_FI_PROF_SM_ACTIVE")
    if len(missing) != 1 or missing[0].get("for") != "10m" or not all(f'"missing_metric", "{field}"' in missing[0]["expr"] for field in required) or "unless on(instance, gpu)" not in missing[0]["expr"] or 'and on(instance) (up{job=~".*dcgm-exporter.*"} == 1)' not in missing[0]["expr"]:
        print(f"FAIL App {sys.argv[2]}: missing per-GPU field alert must cover required signals, require an up exporter and wait ten minutes", file=sys.stderr); sys.exit(1)
    for key, body in dashboards[0]["data"].items():
        _json.loads(body)
    # gpu:tflops is the series the ClusterMAX audit reads. It must be the expression the dashboard
    # used inline, and the tenant dashboard's TFLOP/s panel must read the recorded series.
    sys.dont_write_bytecode = True
    spec = importlib.util.spec_from_file_location("render", f"{sys.argv[4]}/render-dashboards.py")
    render = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(render)
    tenant = render.VARIANTS["tenant"]
    records = [r for g in rules[0]["spec"]["groups"] for r in g["rules"] if r.get("record") == "gpu:tflops"]
    if len(records) != 1 or records[0]["expr"] != render.tflops_expr(tenant):
        print(f"FAIL App {sys.argv[2]}: needs one gpu:tflops recording rule equal to render-dashboards.py tflops_expr", file=sys.stderr)
        sys.exit(1)
    if not all(f"{l}" in render.tflops_expr(tenant) for l in ("Hostname", "gpu", "modelName")):
        print(f"FAIL App {sys.argv[2]}: gpu:tflops must keep the Hostname, gpu and modelName labels", file=sys.stderr)
        sys.exit(1)
    body = _json.loads(next(iter(dashboards[0]["data"].values())))
    panel = next(p for p in body["panels"] if p["title"].startswith("TFLOP/s"))
    if [t["expr"] for t in panel["targets"]] != ["gpu:tflops"]:
        print(f"FAIL App {sys.argv[2]}: the tenant TFLOP/s panel must read gpu:tflops", file=sys.stderr)
        sys.exit(1)
if sys.argv[2] == "fleet-observability-health-checks":
    cron = [d for d in docs if d.get("kind") == "CronJob"]
    if {c["metadata"]["name"] for c in cron} != {"gpu-healthcheck-weekly", "gpu-healthcheck-burn-in", "gpu-healthcheck-dcgm-diag", "gpu-healthcheck-nccl", "gpu-healthcheck-gpu-burn", "gpu-healthcheck-ib-write-bw", "gpu-healthcheck-nvbandwidth"}:
        print(f"FAIL App {sys.argv[2]}: expected the weekly, burn-in and five per-check CronJobs, found {[c['metadata']['name'] for c in cron]}", file=sys.stderr)
        sys.exit(1)
    weekly = next(c for c in cron if c["metadata"]["name"] == "gpu-healthcheck-weekly")
    if weekly["spec"].get("suspend") or any(c["spec"].get("suspend") is not True for c in cron if c is not weekly):
        print(f"FAIL App {sys.argv[2]}: only gpu-healthcheck-weekly may be unsuspended", file=sys.stderr)
        sys.exit(1)
    runner = next(d for d in docs if d.get("kind") == "ConfigMap" and d["metadata"]["name"] == "gpu-healthcheck-runner")
    for key in ("run.sh", "job-dcgm-diag.yaml", "job-nccl.yaml", "job-gpu-burn.yaml", "job-ib-write-bw.yaml", "job-nvbandwidth.yaml"):
        if key not in runner["data"]:
            print(f"FAIL App {sys.argv[2]}: runner ConfigMap lacks {key}", file=sys.stderr); sys.exit(1)
        if key.endswith(".yaml"):
            job = yaml.safe_load(runner["data"][key].replace("__GPUS__", "1"))
            # The dispatcher fills these from its environment, so the weekly and burn-in
            # CronJobs can share the templates; a literal here would ignore the burn-in settings.
            if job["spec"]["activeDeadlineSeconds"] != "__DEADLINE__":
                print(f"FAIL App {sys.argv[2]}: {key} must take activeDeadlineSeconds from __DEADLINE__", file=sys.stderr); sys.exit(1)
    if "-r __DIAG_LEVEL__" not in runner["data"]["job-dcgm-diag.yaml"] or "-tc __GPU_BURN_SECONDS__" not in runner["data"]["job-gpu-burn.yaml"]:
        print(f"FAIL App {sys.argv[2]}: dcgmi diag and gpu-burn must read __DIAG_LEVEL__ and __GPU_BURN_SECONDS__", file=sys.stderr); sys.exit(1)
    for placeholder in ("__DEADLINE__", "__DIAG_LEVEL__", "__GPU_BURN_SECONDS__"):
        if placeholder not in runner["data"]["run.sh"]:
            print(f"FAIL App {sys.argv[2]}: run.sh does not fill {placeholder}", file=sys.stderr); sys.exit(1)
    ib = yaml.safe_load(runner["data"]["job-ib-write-bw.yaml"].replace("__GPUS__", "1"))
    if not ib["spec"]["template"]["spec"]["containers"][0]["securityContext"].get("privileged"):
        print(f"FAIL App {sys.argv[2]}: ib-write-bw must be privileged to open /dev/infiniband", file=sys.stderr); sys.exit(1)
    def env(c):
        container = c["spec"]["jobTemplate"]["spec"]["template"]["spec"]["containers"][0]
        return {e["name"]: e["value"] for e in container["env"]}, container["command"][2:]
    wenv, wchecks = env(weekly)
    if wchecks != ["dcgm-diag", "nccl", "gpu-burn"] or wenv["GPU_BURN_SECONDS"] != "300" or wenv["DIAG_LEVEL"] != "3" or wenv["TIMEOUT_MINUTES"] != "45":
        print(f"FAIL App {sys.argv[2]}: with Stack defaults the weekly run must be dcgm-diag, nccl, gpu-burn (300 s, diag 3, 45 min), found {wchecks} {wenv}", file=sys.stderr); sys.exit(1)
    burn = next(c for c in cron if c["metadata"]["name"] == "gpu-healthcheck-burn-in")
    benv, bchecks = env(burn)
    if bchecks[:3] != ["dcgm-diag", "nccl", "gpu-burn"] or benv["DIAG_LEVEL"] != "4" or benv["GPU_BURN_SECONDS"] != "7200" or benv["TIMEOUT_MINUTES"] != "180":
        print(f"FAIL App {sys.argv[2]}: the burn-in must run diag level 4, nccl and gpu-burn for 7200 s with 180 min per check, found {bchecks} {benv}", file=sys.stderr); sys.exit(1)
    # Nodes run one after another, so a deadline sized from the check count alone kills a run on a
    # larger fleet: the dispatchers carry only a sub-week backstop.
    for c in cron:
        if c["spec"]["jobTemplate"]["spec"]["activeDeadlineSeconds"] != 518400:
            print(f"FAIL App {sys.argv[2]}: {c['metadata']['name']} dispatcher deadline must be the 6-day backstop", file=sys.stderr); sys.exit(1)
if sys.argv[2] == "fleet-observability-dashboards":
    import json as _json
    for d in docs:
        for key, body in (d.get("data") or {}).items():
            _json.loads(body)
for d in docs:
    if d.get("kind") == "Job":
        spec = d["spec"]["template"]["spec"]
        ctx = spec.get("securityContext") or {}
        for c in spec["containers"]:
            sc = c.get("securityContext") or {}
            if not (ctx.get("runAsNonRoot") and sc.get("allowPrivilegeEscalation") is False and sc.get("readOnlyRootFilesystem") and (sc.get("capabilities") or {}).get("drop") == ["ALL"]):
                print(f"FAIL App {sys.argv[2]}: Job container {c['name']} is not hardened", file=sys.stderr)
                sys.exit(1)
            if not (c.get("resources") or {}).get("requests") or not (c.get("resources") or {}).get("limits"):
                print(f"FAIL App {sys.argv[2]}: Job container {c['name']} needs requests and limits", file=sys.stderr)
                sys.exit(1)
RENDERED
  echo "ok App $app renders as task $task"
done

# Renders the Stack never produces with its own values: an App installed on its own (no values,
# so only the template guards apply), each Alertmanager receiver type, and the profiling switch.
python3 - "$root" "$work" <<'CASES'
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

import yaml

root, work = Path(sys.argv[1]), Path(sys.argv[2])
failed = []


def render(name, template, values, namespace="monitoring"):
    chart = work / f"case-{name}"
    (chart / "templates").mkdir(parents=True)
    (chart / "Chart.yaml").write_text("apiVersion: v2\nname: case\nversion: 0.0.0\n")
    (chart / "templates" / "t.yaml").write_text(template + "\n")
    (chart / "values.yaml").write_text(yaml.safe_dump(values))
    out = subprocess.run(["helm", "template", "case", str(chart), "--namespace", namespace], capture_output=True, text=True)
    if out.returncode:
        failed.append(f"{name}: does not render: {out.stderr.strip()}")
        return []
    return [d for d in yaml.safe_load_all(out.stdout) if d]


def app(path):
    return yaml.safe_load((root / path).read_text())["spec"]


# Health checks without the Stack: the guards must match the App's parameter defaults.
health = app("apps/05-health-checks.yaml")["config"]["manifests"]
for name, values, cordon in (("health-defaults", {}, "true"), ("health-no-cordon", {"cordonOnFailure": "false"}, "false")):
    docs = render(name, health, {"__image__": "img", **values})
    weekly = next((d for d in docs if d.get("kind") == "CronJob" and d["metadata"]["name"] == "gpu-healthcheck-weekly"), None)
    if weekly is None:
        failed.append(f"{name}: no gpu-healthcheck-weekly"); continue
    container = weekly["spec"]["jobTemplate"]["spec"]["template"]["spec"]["containers"][0]
    env = {e["name"]: e["value"] for e in container["env"]}
    if env["CORDON_ON_FAILURE"] != cordon:
        failed.append(f"{name}: CORDON_ON_FAILURE is {env['CORDON_ON_FAILURE']!r}, expected {cordon!r} (App default is on)")
    if container["command"][2:] != ["dcgm-diag", "nccl", "gpu-burn"] or env["GPU_BURN_SECONDS"] != "300":
        failed.append(f"{name}: the default weekly run must be dcgm-diag, nccl and a 300 s gpu-burn, found {container['command'][2:]} {env}")
print("ok health checks render with the App defaults when installed without the Stack")

# Alertmanager receivers.
values_text = app("apps/03-kube-prometheus-stack.yaml")["config"]["values"]
receivers = {
    "none": ({}, "null", None),
    "webhook": ({"alertWebhookUrl": "https://hooks.example.com/am"}, "fleet-observability-webhook", ("webhook_configs", "url", "https://hooks.example.com/am")),
    "slack": ({"alertReceiver": "slack", "alertWebhookUrl": "https://hooks.slack.example.com/T/B/x"}, "fleet-observability-slack", ("slack_configs", "api_url", "https://hooks.slack.example.com/T/B/x")),
    "pagerduty": ({"alertReceiver": "pagerduty", "alertPagerDutyRoutingKey": "0123abcd"}, "fleet-observability-pagerduty", ("pagerduty_configs", "routing_key", "0123abcd")),
    "pagerduty-no-key": ({"alertReceiver": "pagerduty", "alertWebhookUrl": "https://hooks.example.com/am"}, "null", None),
    "slack-no-url": ({"alertReceiver": "slack", "alertPagerDutyRoutingKey": "0123abcd"}, "null", None),
}
for name, (values, route, block) in receivers.items():
    docs = render(f"alerts-{name}", values_text, values)
    if not docs:
        continue
    config = docs[0]["alertmanager"]["config"]
    if config["route"]["receiver"] != route:
        failed.append(f"alerts {name}: route receiver is {config['route']['receiver']!r}, expected {route!r}")
    by_name = {r["name"]: r for r in config["receivers"]}
    if block is None:
        if set(by_name) != {"null"}:
            failed.append(f"alerts {name}: expected only the null receiver, found {sorted(by_name)}")
        continue
    key, field, value = block
    entries = (by_name.get(route) or {}).get(key) or []
    if len(entries) != 1 or entries[0].get(field) != value or entries[0].get("send_resolved") is not True:
        failed.append(f"alerts {name}: receiver {route} must hold one {key} entry with {field} and send_resolved, found {by_name.get(route)}")
    if set(by_name[route]) != {"name", key}:
        failed.append(f"alerts {name}: receiver {route} must hold only {key}, found {sorted(by_name[route])}")
print("ok Alertmanager renders the null, webhook, slack and pagerduty receivers")

# Control plane components a cluster cannot scrape: kube-prometheus-stack gates each one's
# Service, ServiceMonitor and default rules (KubeSchedulerDown and the like) on its enabled flag.
docs = render("control-plane", values_text, {})
if docs:
    on = [c for c in ("kubeScheduler", "kubeControllerManager", "kubeEtcd", "kubeProxy") if (docs[0].get(c) or {}).get("enabled") is not False]
    if on:
        failed.append(f"control plane: {on} must be disabled, or their targets stay down and their alerts always fire")
    # One kube-prometheus-stack per cluster: the Run:ai Stack finds the operator Deployment by
    # this name, and Helm refuses a second install that pins the same names.
    if docs[0].get("fullnameOverride") != "kube-prometheus-stack":
        failed.append(f"kube-prometheus-stack: fullnameOverride must be kube-prometheus-stack, found {docs[0].get('fullnameOverride')!r}")
print("ok kube-prometheus-stack skips the control plane components a cluster cannot scrape and pins its resource names")

# The gpuoperator task's parameters, rendered as the Stack renders them. Profiling for all users:
# the driverconfig App's ConfigMap and the name the task passes to the bundled template agree.
driver = app("apps/07-gpu-driver-config.yaml")["config"]["manifests"]
gpu_task = next(t for t in yaml.safe_load((root / "stacktemplate-gpu-cluster.yaml").read_text())["spec"]["tasks"] if t["name"] == "gpuoperator")
operator_params = "\n".join(f"{k}: '{v}'" for k, v in gpu_task["argoCDApplication"]["parameters"].items())


def operator(name, **switches):
    values = {"profilingForAllUsers": "false", "driverPreinstalled": "false", "tenantMonitoring": "true", "argoProject": "default", "gpuOperatorVersion": "v0", **switches}
    rendered = render(f"operator-{name}", operator_params, values)
    return rendered[0] if rendered else {}


for on in (False, True):
    switch = "true" if on else "false"
    docs = render(f"driver-{switch}", driver, {"profilingForAllUsers": switch})
    cm = docs[0] if docs else {}
    data = cm.get("data") or {}
    if on and data.get("nvidia.conf", "").split() != ["NVreg_RestrictProfilingToAdminUsers=0"]:
        failed.append(f"driver config on: nvidia.conf must hold only NVreg_RestrictProfilingToAdminUsers=0 (the driver container adds 'options nvidia'), found {data}")
    if not on and "nvidia.conf" in data:
        failed.append("driver config off: must not carry nvidia.conf")
    params = operator(f"profiling-{switch}", profilingForAllUsers=switch)
    if params.get("driverVersion") != "595.91.07":
        failed.append(f"GPU Operator must pin driver 595.91.07, found {params.get('driverVersion')!r}")
    name = params.get("driverKernelModuleConfigName")
    expected = cm.get("metadata", {}).get("name") if on else ""
    if name != expected:
        failed.append(f"gpuoperator task with profilingForAllUsers={switch}: driverKernelModuleConfigName is {name!r}, expected {expected!r}")
# Bundled defaults this Stack overrides: per-pod attribution, and the driver and ServiceMonitor
# switches. Parameter values are strings; the bundled template takes "true" and "false".
for name, switches, expected in (
    ("defaults", {}, {"driverEnabled": "true", "dcgmExporterServiceMonitorEnabled": "true"}),
    ("driver-preinstalled", {"driverPreinstalled": "true"}, {"driverEnabled": "false"}),
    ("no-tenant-monitoring", {"tenantMonitoring": "false"}, {"dcgmExporterServiceMonitorEnabled": "false"}),
):
    params = operator(name, **switches)
    for key, value in {"dcgmExporterEnablePodLabels": "true", "dcgmExporterEnablePodUID": "true", **expected}.items():
        if params.get(key) != value:
            failed.append(f"gpuoperator task ({name}): {key} is {params.get(key)!r}, expected {value!r}")
print("ok the gpuoperator task passes the driver pin, the kernel module ConfigMap and the dcgm-exporter switches")

# Removal policy: deleting the host Stack is refused while clusters remain enrolled. The connector
# App's pre-delete hook Job lists the clusters whose values enable integrations.observability with
# this connector; allowRemovalWithEnrolledClusters is the override.
connector = app("apps/00-connector.yaml")["config"]["manifests"]
host = yaml.safe_load((root / "stacktemplate-host.yaml").read_text())["spec"]
override = next((p for p in host["parameters"] if p["variable"] == "allowRemovalWithEnrolledClusters"), {})
if override.get("type") != "boolean" or override.get("defaultValue") != "false":
    failed.append("stacktemplate-host.yaml: allowRemovalWithEnrolledClusters must be a boolean parameter that defaults to \"false\"")
passed = next(t for t in host["tasks"] if t["name"] == "connector")["app"]["parameters"].get("allowRemovalWithEnrolledClusters", "")
if ".Values.allowRemovalWithEnrolledClusters" not in passed:
    failed.append("stacktemplate-host.yaml task connector: must pass allowRemovalWithEnrolledClusters to the connector App")


def removal(name, values):
    docs = render(name, connector, {"__image__": "img", "platformHost": "https://platform.example.com", **values})
    by_kind = {d["kind"]: d for d in docs if d["metadata"]["name"] == "fleet-observability-connector-removal-check"}
    for kind in ("ServiceAccount", "Role", "RoleBinding", "ClusterRole", "ClusterRoleBinding", "Job"):
        if (by_kind.get(kind, {}).get("metadata", {}).get("annotations") or {}).get("helm.sh/hook") != "pre-delete":
            failed.append(f"{name}: the connector App must render a pre-delete {kind} named fleet-observability-connector-removal-check")
            return None, None
    check = next(d for d in docs if d["kind"] == "Job" and d["metadata"]["name"] == "fleet-observability-connector-check")
    job = by_kind["Job"]
    container = job["spec"]["template"]["spec"]["containers"][0]
    if job["spec"].get("backoffLimit") != 0 or container["image"] != check["spec"]["template"]["spec"]["containers"][0]["image"]:
        failed.append(f"{name}: the removal check Job needs backoffLimit 0 and the Platform image of the install check")
    if job["spec"]["template"]["spec"].get("serviceAccountName") != by_kind["ServiceAccount"]["metadata"]["name"]:
        failed.append(f"{name}: the removal check Job must run as its own ServiceAccount")
    # Clusters live in every project namespace, so the grant is cluster-wide; keep it to one verb.
    if by_kind["ClusterRole"]["rules"] != [{"apiGroups": ["storage.loft.sh"], "resources": ["virtualclusterinstances"], "verbs": ["list"]}]:
        failed.append(f"{name}: the removal check ClusterRole may only list virtualclusterinstances, found {by_kind['ClusterRole']['rules']}")
    # The run-time override is one annotation on one ConfigMap; the grant must not reach further.
    if by_kind["Role"]["rules"] != [{"apiGroups": [""], "resources": ["configmaps"], "resourceNames": ["fleet-observability-connector-info"], "verbs": ["get"]}]:
        failed.append(f"{name}: the removal check Role may only get the connector-info ConfigMap, found {by_kind['Role']['rules']}")
    info = next((d for d in docs if d["kind"] == "ConfigMap" and d["metadata"]["name"] == "fleet-observability-connector-info"), {})
    if by_kind["Role"]["metadata"].get("namespace") != info.get("metadata", {}).get("namespace"):
        failed.append(f"{name}: the removal check Role must live in the connector-info ConfigMap's namespace")
    for binding in ("RoleBinding", "ClusterRoleBinding"):
        subject = by_kind[binding]["subjects"][0]
        if (subject["name"], subject["namespace"]) != (by_kind["ServiceAccount"]["metadata"]["name"], by_kind["ServiceAccount"]["metadata"]["namespace"]):
            failed.append(f"{name}: the {binding} must bind the removal check ServiceAccount")
    # hook-succeeded on the RBAC objects too: a finished removal must not leave a ServiceAccount
    # that can read every cluster's values.
    for kind, doc in by_kind.items():
        if doc["metadata"]["annotations"].get("helm.sh/hook-delete-policy") != "before-hook-creation,hook-succeeded":
            failed.append(f"{name}: removal check {kind} must be deleted before re-creation and after a successful removal")
    return container["args"][0], {e["name"]: e["value"] for e in container["env"]}


# README cleanup must target the rendered hook resources, including the split namespace when
# platformNamespace differs from the App's release namespace.
release_namespace = app("apps/00-connector.yaml")["defaultNamespace"]
readme = (root / "README.md").read_text()
cleanup = re.search(r"After Platform gives up, remove them:.*?```bash\n(.*?)\n  ```", readme, re.S)
commands = [line.strip() for line in cleanup.group(1).splitlines()] if cleanup else []
for namespace in (release_namespace, "other-platform"):
    docs = render(f"cleanup-{namespace}", connector, {"__image__": "img", "platformHost": "https://platform.example.com", "platformNamespace": namespace}, namespace=release_namespace)
    resources = {d["kind"]: d["metadata"] for d in docs if d["metadata"]["name"].endswith("-connector-removal-check")}
    if len(resources) != 6:
        failed.append(f"cleanup-{namespace}: expected six removal-check resources, found {sorted(resources)}")
        continue
    expected_namespaces = {"Job": namespace, "ServiceAccount": namespace, "Role": release_namespace, "RoleBinding": release_namespace}
    for kind, expected in expected_namespaces.items():
        if resources[kind].get("namespace") != expected:
            failed.append(f"cleanup-{namespace}: {kind} namespace is {resources[kind].get('namespace')!r}, expected {expected!r}")
    if namespace == release_namespace:
        expected_commands = [
            f"kubectl -n {resources['Job']['namespace']} delete job,serviceaccount {resources['Job']['name']}",
            f"kubectl -n {resources['Role']['namespace']} delete role,rolebinding {resources['Role']['name']}",
            f"kubectl delete clusterrole,clusterrolebinding {resources['ClusterRole']['name']}",
        ]
        if commands != expected_commands or len({r['name'] for r in resources.values()}) != 1:
            failed.append(f"README Remove cleanup commands must match rendered removal-check names and namespaces: {commands!r} != {expected_commands!r}")

script, env = removal("removal-default", {})
allow_script, allow_env = removal("removal-override", {"allowRemovalWithEnrolledClusters": "true"})
if script and allow_script:
    if env.get("ALLOW_REMOVAL") != "false" or allow_env.get("ALLOW_REMOVAL") != "true":
        failed.append(f"removal check: ALLOW_REMOVAL must follow allowRemovalWithEnrolledClusters, found {env.get('ALLOW_REMOVAL')!r} and {allow_env.get('ALLOW_REMOVAL')!r}")
    # The override exits before the Job touches the API.
    out = subprocess.run(["sh", "-c", allow_script], env={"PATH": "/usr/bin:/bin", **allow_env}, capture_output=True, text=True)
    if out.returncode != 0:
        failed.append(f"removal check with the override on must exit 0, exited {out.returncode}: {out.stderr.strip()}")

    # The match. A cluster's values are a YAML string; these are the shapes it has to read.
    # same-instance values are from a cluster created by the fleet-observability-tenant template.
    fixtures = {
        "p-default/block-style": 'integrations:\n  observability:\n    enabled: true\n    connector: "fleet-observability"\n  argoCD:\n    enabled: true\n',
        "p-default/flow-style": "integrations: {observability: {enabled: true, connector: fleet-observability}}\n",
        "p-default/comments": "# integrations off\nintegrations:\n  observability:   # reports to the fleet\n    connector: fleet-observability # default\n    enabled: true\n",
        "p-a/same-instance": 'controlPlane:\n  coredns:\n    enabled: true\n    embedded: true\n\nnetworking:\n  resolveDNS:\n    - service: "vcluster-platform/gateway-fleet-observability"\n      target:\n        hostService: "vcluster-platform/gateway-fleet-observability"\n\nintegrations:\n  observability:\n    enabled: true\n    connector: "fleet-observability"\n  argoCD:\n    enabled: true\n    connector: "argocd"\n',
        "p-default/disabled": "integrations:\n  observability:\n    enabled: false\n    connector: fleet-observability\n",
        "p-default/other-connector": "integrations:\n  observability:\n    enabled: true\n    connector: fleet-observability-2\n",
        "p-default/commented-out": "integrations:\n  argoCD:\n    enabled: true\n#  observability:\n#    enabled: true\n#    connector: fleet-observability\n",
        "p-default/mentions-only": 'networking:\n  resolveDNS:\n    - service: "vcluster-platform/gateway-fleet-observability"\n',
        "p-default/no-values": "",
    }
    expected = ["p-default/block-style", "p-default/flow-style", "p-default/comments", "p-a/same-instance"]
    match = re.search(r"<<'TEMPLATE'\n(.*?)\nTEMPLATE\n", script, re.S)
    if not match:
        failed.append("removal check: the Job script must write its helm template from a TEMPLATE heredoc")
    else:
        docs = render("removal-match", match.group(1), {"connectorId": "fleet-observability", "clusters": [{"name": k, "values": v} for k, v in fixtures.items()]})
        got = (docs[0].get("enrolled") if docs else "").split()
        if got != expected:
            failed.append(f"removal check: expected enrolled clusters {expected}, found {got}")
    # The whole Job script, with kubectl replaced by the fixtures as VirtualClusterInstances: one
    # with rendered template values in status, one with inline values in spec. Needs jq, as the
    # Platform image has; skipped without it.
    if shutil.which("jq"):
        bin_dir, tmp = work / "removal-bin", work / "removal-tmp"
        bin_dir.mkdir()
        items = []
        for i, (key, values) in enumerate(fixtures.items()):
            namespace, name = key.split("/")
            item = {"metadata": {"namespace": namespace, "name": name}, "spec": {}, "status": {}}
            if i % 2:
                item["spec"] = {"template": {"helmRelease": {"values": values}}}
            else:
                item["status"] = {"virtualCluster": {"helmRelease": {"values": values}}}
            items.append(item)
        (work / "instances.json").write_text(json.dumps({"items": items}))
        # Answers the two reads the script makes: the override annotation, then the instances.
        (bin_dir / "kubectl").write_text(f"#!/bin/sh\ncase \"$*\" in\n  *'get configmap fleet-observability-connector-info'*allow-removal*) printf '%s' \"$ANNOTATION\" ;;\n  *virtualclusterinstances.storage.loft.sh*) cat {work / 'instances.json'} ;;\n  *) echo \"unexpected kubectl $*\" >&2; exit 1 ;;\nesac\n")
        (bin_dir / "kubectl").chmod(0o755)
        local = script.replace("/tmp/enrolled", str(tmp))
        # The annotation is the override for a removal already held: only the value "true" counts.
        for connector_id, annotation, code, names in (("fleet-observability", "", 1, expected), ("fleet-observability", "false", 1, expected), ("fleet-observability", "true", 0, []), ("nobody-uses-this", "", 0, [])):
            shutil.rmtree(tmp, ignore_errors=True)
            out = subprocess.run(["sh", "-c", local], env={**os.environ, "PATH": f"{bin_dir}:{os.environ['PATH']}", "CONNECTOR_ID": connector_id, "INFO_NAMESPACE": "vcluster-platform", "ALLOW_REMOVAL": "false", "ANNOTATION": annotation}, capture_output=True, text=True)
            listed = [l.strip() for l in out.stderr.splitlines() if l.startswith("  p-")]
            if out.returncode != code or listed != names:
                failed.append(f"removal check for connector {connector_id} with annotation {annotation!r}: expected exit {code} naming {names}, exited {out.returncode} naming {listed}: {out.stderr.strip()}")
        print("ok the removal check refuses while clusters are enrolled, names them, and passes when none are")
    else:
        print("skip the removal check Job script end to end: jq is not installed")
print("ok the connector App renders the pre-delete removal check, its match and the override")

if failed:
    for f in failed:
        print(f"FAIL {f}", file=sys.stderr)
    sys.exit(1)
CASES
