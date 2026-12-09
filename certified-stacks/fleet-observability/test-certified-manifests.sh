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
# The inline GPU Operator task is a copy of this bundled template with extra DCGM fields.
BUNDLED_GPU_OPERATOR = "pkg/defaults/argocdtemplates/gpu/nvidia-gpu-operator.yaml"
REQUIRED_DCGM_FIELDS = {"DCGM_FI_PROF_SM_ACTIVE", "DCGM_FI_PROF_SM_OCCUPANCY", "DCGM_FI_DEV_ECC_SBE_VOL_TOTAL", "DCGM_FI_DEV_ECC_DBE_VOL_TOTAL", "DCGM_FI_PROF_NVLINK_RX_BYTES", "DCGM_FI_PROF_NVLINK_TX_BYTES", "DCGM_FI_DEV_NVLINK_ERROR_DL_CRC", "DCGM_FI_DEV_NVLINK_ERROR_DL_RECOVERY", "DCGM_FI_DEV_NVLINK_ERROR_DL_REPLAY"}

# Parameters declared by the ArgoCDApplicationTemplates vCluster Platform bundles, as of
# loft-enterprise main on 2026-10-28 (pkg/defaults/argocdtemplates). Refresh when a task starts
# passing a parameter that is not listed here.
BUNDLED = {
    "fleet-observability-prometheus": {"destinationNamespace", "prometheusStorageSize", "metricsBackendTLSSecret", "version", "repoURL", "project", "resources"},
    "fleet-observability-grafana": {"destinationNamespace", "platformHost", "grafanaAdminGroup", "grafanaCertSecret", "version", "repoURL", "project", "resources"},
    "cluster-collector": {"destinationNamespace", "project", "gatewaySecretName", "otlpCaData", "collectionInterval", "collectLogs", "bearerToken", "otelDaemonResources", "otelDeployResources"},
    "nvidia-gpu-operator": {"destinationNamespace", "project", "version", "repoURL", "releaseName", "chart", "operatorDefaultRuntime", "driverEnabled", "driverVersion", "toolkitEnabled", "devicePluginEnabled", "cdiEnabled", "migManagerEnabled", "migStrategy", "dcgmEnabled", "dcgmVersion", "dcgmExporterEnabled", "dcgmExporterVersion", "dcgmExporterServiceMonitorEnabled", "dcgmExporterEnablePodLabels", "dcgmExporterEnablePodUID", "dcgmExporterCustomMetricsEnabled", "nfdEnabled", "gfdEnabled", "nodeStatusExporterEnabled"},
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
                if task["name"] == "gpuoperator":
                    values = ((ispec.get("source") or {}).get("helm") or {}).get("values", "")
                    missing = REQUIRED_DCGM_FIELDS - dcgm_fields(values)
                    if missing:
                        errors.append(f"{twhere}: the DCGM field list lacks {sorted(missing)}")
                    if "serviceMonitor" not in values:
                        errors.append(f"{twhere}: the inline GPU Operator must render the dcgm-exporter ServiceMonitor switch")
                    stacks.setdefault("_gpuoperator", {})["spec"] = ispec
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

gpuoperator = stacks.pop("_gpuoperator", None)
if set(stacks) != STACKS:
    errors.append(f"expected StackTemplates {sorted(STACKS)}, found {sorted(stacks)}")

# The inline GPU Operator task must stay a superset of the bundled template: same chart, the
# bundled field list plus ours. Checked against a loft-enterprise checkout when given.
enterprise = os.environ.get("LOFT_ENTERPRISE_PATH")
if enterprise and gpuoperator:
    bundled = yaml.safe_load((Path(enterprise) / BUNDLED_GPU_OPERATOR).read_text())
    bspec = bundled["spec"]["template"]["spec"]
    bparams = {p["variable"]: p.get("defaultValue") for p in bundled["spec"]["parameters"]}
    ours = gpuoperator["spec"]
    if (ours.get("source") or {}).get("repoURL") != bparams.get("repoURL") or (ours.get("source") or {}).get("chart") != bparams.get("chart"):
        errors.append("drift: the inline GPU Operator task's chart source differs from the bundled template")
    bundled_fields = dcgm_fields(bspec["source"]["helm"]["values"])
    ours_fields = dcgm_fields(((ours.get("source") or {}).get("helm") or {}).get("values", ""))
    if not bundled_fields <= ours_fields:
        errors.append(f"drift: the inline GPU Operator task lacks bundled DCGM fields {sorted(bundled_fields - ours_fields)}")
    if ((ours.get("source") or {}).get("helm") or {}).get("releaseName") != bparams.get("releaseName"):
        errors.append("drift: the inline GPU Operator task's release name differs from the bundled template")
    print("ok drift check of the inline GPU Operator task against", BUNDLED_GPU_OPERATOR)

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
import subprocess
import sys
from pathlib import Path

import yaml

root, work = Path(sys.argv[1]), Path(sys.argv[2])
failed = []


def render(name, template, values):
    chart = work / f"case-{name}"
    (chart / "templates").mkdir(parents=True)
    (chart / "Chart.yaml").write_text("apiVersion: v2\nname: case\nversion: 0.0.0\n")
    (chart / "templates" / "t.yaml").write_text(template + "\n")
    (chart / "values.yaml").write_text(yaml.safe_dump(values))
    out = subprocess.run(["helm", "template", "case", str(chart), "--namespace", "monitoring"], capture_output=True, text=True)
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
print("ok kube-prometheus-stack skips the control plane components a cluster cannot scrape")

# Profiling for all users: the App's ConfigMap and the inline GPU Operator values agree.
driver = app("apps/07-gpu-driver-config.yaml")["config"]["manifests"]
gpu_task = next(t for t in yaml.safe_load((root / "stacktemplate-gpu-cluster.yaml").read_text())["spec"]["tasks"] if t["name"] == "gpuoperator")
operator_values = gpu_task["argoCDApplication"]["template"]["spec"]["source"]["helm"]["values"]
for on in (False, True):
    switch = "true" if on else "false"
    docs = render(f"driver-{switch}", driver, {"profilingForAllUsers": switch})
    cm = docs[0] if docs else {}
    data = cm.get("data") or {}
    if on and data.get("nvidia.conf", "").split() != ["NVreg_RestrictProfilingToAdminUsers=0"]:
        failed.append(f"driver config on: nvidia.conf must hold only NVreg_RestrictProfilingToAdminUsers=0 (the driver container adds 'options nvidia'), found {data}")
    if not on and "nvidia.conf" in data:
        failed.append("driver config off: must not carry nvidia.conf")
    rendered = render(f"operator-{switch}", operator_values, {"profilingForAllUsers": switch, "driverPreinstalled": "false", "tenantMonitoring": "true"})
    operator_driver = (rendered[0] if rendered else {}).get("driver") or {}
    if operator_driver.get("version") != "595.91.07":
        failed.append(f"GPU Operator must pin driver 595.91.07, found {operator_driver.get('version')!r}")
    name = operator_driver.get("kernelModuleConfig", {}).get("name")
    expected = cm.get("metadata", {}).get("name") if on else ""
    if name != expected:
        failed.append(f"GPU Operator values with profilingForAllUsers={switch}: kernelModuleConfig.name is {name!r}, expected {expected!r}")
print("ok profilingForAllUsers wires the kernel module ConfigMap into the GPU Operator")

if failed:
    for f in failed:
        print(f"FAIL {f}", file=sys.stderr)
    sys.exit(1)
CASES
