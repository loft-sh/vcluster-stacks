#!/usr/bin/env bash
# Static checks for the Agent Sandboxes Stack: the invariants the Platform does not validate
# for you. Modeled on certified-stacks/nvsentinel/test-certified-manifests.sh and
# community-stacks/nvidia-gpu-operator/test-manifests.sh.
#
#   ./test-manifests.sh
#
# Renders the graph the way the Platform would, for the default parameters and for variants
# that take the other branches of the conditionals (Chrome instead of Python, egress off,
# Calico forced): StackTemplate tasks first, then each task's App manifests rendered as the
# Helm chart the Platform builds from them.
#
# The checks are the ones this Stack's review history says matter: every sandbox type a user
# can pick must ship a template *and* a warm pool that names it (a claim names a warm pool, so
# a template without one can never be claimed); the identity the README's client flow uses
# (namespace, service account, claim and port-forward RBAC) must actually be created by the
# Stack; the Agent Sandbox controller must not start before vNode's containerd restart is
# over; teardown must record its result instead of reporting success unconditionally; and
# the Stack must not ship a NodeProvider (clusters bring their own, via private nodes).
#
# Needs bash >= 4, python3 with PyYAML and helm. Exits 1 on failures, 2 on a missing prerequisite.
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

missing=()
[[ "${BASH_VERSINFO[0]}" -ge 4 ]] || missing+=("bash >= 4 (running ${BASH_VERSION}; macOS /bin/bash is 3.2, try 'brew install bash')")
for tool in python3 helm; do
  command -v "$tool" >/dev/null || missing+=("$tool")
done
command -v python3 >/dev/null && { python3 -c 'import yaml' 2>/dev/null || missing+=("PyYAML (python3 -m pip install pyyaml)"); }
if [[ "${#missing[@]}" -gt 0 ]]; then
  echo "cannot run: missing prerequisite(s)" >&2
  printf '  - %s\n' "${missing[@]}" >&2
  exit 2
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

python3 - "$root" "$work" "$@" <<'CHECKS'
import copy
import json
import re
import subprocess
import sys
from pathlib import Path

import yaml

root, work = Path(sys.argv[1]), Path(sys.argv[2])
errors = []


def fail(msg):
    errors.append(msg)
    print(f"FAIL: {msg}")


def rel(path):
    return str(Path(path).relative_to(root))


STACK = "agent-sandbox"
TEMPLATE = "agent-sandbox-private-nodes"
API = "management.loft.sh/v1"
TYPES = {"string", "multiline", "boolean", "number", "password", None}
VALUES_REF = re.compile(r"\.Values\.([A-Za-z_][A-Za-z0-9_]*)")
OUTPUTS_REF = re.compile(r"\.Outputs\.([A-Za-z0-9_]+)\.([A-Za-z0-9_]+)")
# Stands in for the image the Platform injects as .Values.__image__.
PLATFORM_IMAGE = "ghcr.io/loft-sh/vcluster-platform:test"


def load(path):
    try:
        return [d for d in yaml.safe_load_all(Path(path).read_text()) if d is not None]
    except yaml.YAMLError as e:
        fail(f"{rel(path)}: not valid YAML: {e}")
        return []


def strings(node, path=()):
    if isinstance(node, dict):
        for k, v in node.items():
            yield from strings(v, path + (k,))
    elif isinstance(node, list):
        for i, v in enumerate(node):
            yield from strings(v, path + (i,))
    elif isinstance(node, str):
        yield path, node


def put(node, path, value):
    for p in path[:-1]:
        node = node[p]
    node[path[-1]] = value


# StackTemplate tasks and Apps are rendered one string at a time with Helm's own engine
# (text/template plus sprig), through tpl. Parameter values are strings, as the Platform
# passes them.
render_chart = work / "render"
(render_chart / "templates").mkdir(parents=True)
(render_chart / "Chart.yaml").write_text("apiVersion: v2\nname: render\nversion: 0.0.0\n")
(render_chart / "templates" / "out.yaml").write_text(
    '{{- $ctx := dict "Values" (omit .Values "__strings" "__outputs") "Outputs" .Values.__outputs "Template" .Template }}\n'
    "{{- range $k, $v := .Values.__strings }}\n"
    "{{ $k }}: {{ tpl $v $ctx | toJson }}\n"
    "{{- end }}\n"
)
counter = {"render": 0, "app": 0}


def as_strings(values):
    return {k: ("" if v is None else str(v)) for k, v in values.items()}


def render(node, values, where, outputs=None):
    """node with every templated string rendered against values; None if Helm refuses."""
    node = copy.deepcopy(node)
    todo = {f"s{i}": (p, s) for i, (p, s) in enumerate(strings(node)) if "{{" in s}
    if not todo:
        return node
    counter["render"] += 1
    vals = as_strings(values)
    vals["__strings"] = {k: s for k, (_, s) in todo.items()}
    vals["__outputs"] = outputs or {}
    vf = work / f"values-{counter['render']}.json"
    vf.write_text(json.dumps(vals))
    r = subprocess.run(["helm", "template", "r", str(render_chart), "-f", str(vf)],
                       capture_output=True, text=True)
    if r.returncode != 0:
        fail(f"{where}: does not render: {r.stderr.strip()}")
        return None
    out = {}
    for d in yaml.safe_load_all(r.stdout):
        out.update(d or {})
    for k, (p, _) in todo.items():
        put(node, p, out[k])
    return node


def render_app(app, passed, release, where):
    """The objects an App's manifests render to, as the Platform deploys them from a Stack
    task: only the task's parameters (no App defaults), plus __image__ when used."""
    manifests = app["spec"]["config"].get("manifests")
    if not manifests:
        return None
    counter["app"] += 1
    chart = work / f"app-{counter['app']}"
    (chart / "templates").mkdir(parents=True)
    (chart / "Chart.yaml").write_text("apiVersion: v2\nname: app\nversion: 0.0.1\n")
    (chart / "templates" / "manifests.yaml").write_text(manifests)
    vals = as_strings(passed)
    if "__image__" in manifests:
        vals["__image__"] = PLATFORM_IMAGE
    vf = work / f"app-values-{counter['app']}.json"
    vf.write_text(json.dumps(vals))
    ns = app["spec"].get("defaultNamespace", "default")
    r = subprocess.run(["helm", "template", release, str(chart), "--namespace", ns, "-f", str(vf)],
                       capture_output=True, text=True)
    if r.returncode != 0:
        fail(f"{where}: does not render: {r.stderr.strip()}")
        return None
    try:
        return [d for d in yaml.safe_load_all(r.stdout) if d]
    except yaml.YAMLError as e:
        fail(f"{where}: rendered output is not YAML: {e}")
        return None


def check_parameters(where, params):
    by_name = {}
    for p in params or []:
        v = p.get("variable")
        if not v:
            fail(f"{where}: parameter without a variable")
            continue
        if v in by_name:
            fail(f"{where}: duplicate parameter {v}")
        by_name[v] = p
        t = p.get("type")
        if t not in TYPES:
            fail(f"{where}: {v} has type {t!r}")
        if not p.get("label"):
            fail(f"{where}: {v} has no label")
        if "defaultValue" not in p:
            continue
        d = str(p["defaultValue"])
        if t == "boolean" and d not in ("true", "false"):
            fail(f"{where}: {v} is a boolean with default {d!r}")
        if t == "number":
            if not re.fullmatch(r"-?[0-9]+", d):
                fail(f"{where}: {v} is a number with default {d!r}")
            elif "min" in p and int(d) < int(p["min"]):
                fail(f"{where}: {v} default {d} is below min {p['min']}")
            elif "max" in p and int(d) > int(p["max"]):
                fail(f"{where}: {v} default {d} is above max {p['max']}")
        options = [str(o) for o in p.get("options") or []]
        if options and d not in options:
            fail(f"{where}: {v} default {d!r} is not one of {options}")
    return by_name


def check_refs(where, node, declared, extra_ok=()):
    for path, s in strings(node):
        for ref in VALUES_REF.findall(s):
            if ref not in declared and ref not in extra_ok:
                fail(f"{where}: {'.'.join(map(str, path))} uses .Values.{ref}, "
                     f"which is not a declared parameter")


# --- The two Platform objects ---------------------------------------------------------------

stack_path = root / "manifests" / "agent-sandbox-stack-template.yaml"
vct_path = root / "manifests" / "virtualclustertemplate.yaml"
for p in (stack_path, vct_path):
    if not p.exists():
        fail(f"{rel(p)}: missing")
if errors:
    print(f"\n{len(errors)} failure(s)")
    sys.exit(1)
stack_docs, vct_docs = load(stack_path), load(vct_path)
if len(stack_docs) != 1 or len(vct_docs) != 1:
    fail("each manifests file must contain exactly one document")
    print(f"\n{len(errors)} failure(s)")
    sys.exit(1)
stack, vct = stack_docs[0], vct_docs[0]

for doc, kind, name, path in ((stack, "StackTemplate", STACK, stack_path),
                              (vct, "VirtualClusterTemplate", TEMPLATE, vct_path)):
    if doc.get("apiVersion") != API or doc.get("kind") != kind:
        fail(f"{rel(path)}: expected {API} {kind}, found {doc.get('apiVersion')} {doc.get('kind')}")
    if doc.get("metadata", {}).get("name") != name:
        fail(f"{rel(path)}: expected name {name}, found {doc.get('metadata', {}).get('name')!r}")

stack_params = check_parameters("agent-sandbox StackTemplate", stack["spec"].get("parameters"))
vct_params = check_parameters("agent-sandbox-private-nodes VirtualClusterTemplate",
                              vct["spec"].get("parameters"))
check_refs("StackTemplate", stack, stack_params, extra_ok=("__image__",))
check_refs("VirtualClusterTemplate", vct, vct_params, extra_ok=("__image__",))

# Defaults that must agree across files: the template's parameters are handed to the Stack,
# so a drifted default only bites when someone deploys one of them on its own.
for v in sorted(set(stack_params) & set(vct_params)):
    a, b = stack_params[v].get("defaultValue"), vct_params[v].get("defaultValue")
    if a is not None and b is not None and str(a) != str(b):
        fail(f"parameter {v}: StackTemplate default {a!r} != VirtualClusterTemplate default {b!r}")

# The Stack ships no NodeProvider: clusters bring their own, selected by the template's
# nodeProvider / node-type parameters. A NodeProvider manifest in this folder would be
# accepted by some Platform versions and rejected by others, and pins everyone to one cloud.
for extra in sorted((root / "manifests").glob("*.yaml")):
    for doc in load(extra):
        if doc.get("kind") == "NodeProvider":
            fail(f"{rel(extra)}: ships a NodeProvider ({doc.get('metadata', {}).get('name')}); "
                 f"clusters must bring their own")
if "nodeProvider" not in vct_params:
    fail("VirtualClusterTemplate: no nodeProvider parameter; the tenant cluster cannot "
         "pick the NodeProvider its private nodes come from")

# The tenant cluster template must deploy this Stack, by the name the StackTemplate declares.


def find_stacks(node):
    found = []
    if isinstance(node, dict):
        if isinstance(node.get("stacks"), list):
            found += [s for s in node["stacks"] if isinstance(s, dict)]
        for v in node.values():
            found += find_stacks(v)
    elif isinstance(node, list):
        for v in node:
            found += find_stacks(v)
    elif isinstance(node, str) and "stacks:" in node:
        # The tenant cluster's helm values are a YAML string inside the template.
        try:
            found += find_stacks(yaml.safe_load(node))
        except yaml.YAMLError:
            pass
    return found


if STACK not in [s.get("name") for s in find_stacks(vct)]:
    fail(f"VirtualClusterTemplate: its stacks list does not deploy the StackTemplate {STACK!r}")

# --- Task graph ------------------------------------------------------------------------------

tasks = {}
for t in stack["spec"].get("tasks") or []:
    name = t.get("name")
    if not name:
        fail("StackTemplate: task without a name")
        continue
    if name in tasks:
        fail(f"StackTemplate: duplicate task {name}")
    tasks[name] = t
    app = (t.get("app") or {}).get("template") or {}
    if app.get("kind") not in (None, "App") and "spec" not in app:
        fail(f"task {name}: app.template is not an App")
    cfg = (app.get("spec") or {}).get("config") or {}
    if not cfg.get("manifests") and not (cfg.get("bash") or {}).get("script"):
        fail(f"task {name}: app has neither manifests nor a bash script")
    for dep in t.get("dependsOn") or []:
        if dep not in tasks and dep not in [x.get("name") for x in stack["spec"].get("tasks") or []]:
            fail(f"task {name}: dependsOn unknown task {dep!r}")

# Acyclic, and every output a task or the Stack publishes resolves to a declared output.
declared_outputs = {}
for name, t in tasks.items():
    declared_outputs[name] = {o.get("name") for o in t.get("outputs") or []}
for name, t in tasks.items():
    for _, s in strings(t):
        for task_name, output in OUTPUTS_REF.findall(s):
            if task_name not in declared_outputs or output not in declared_outputs[task_name]:
                fail(f"task {name}: uses .Outputs.{task_name}.{output}, which is not a "
                     f"declared output of task {task_name!r}")
for out in stack["spec"].get("publishedOutputs") or []:
    src = (out.get("fromTask") or {})
    if src.get("task") not in declared_outputs or src.get("output") not in declared_outputs.get(src.get("task"), set()):
        fail(f"publishedOutputs: {out.get('name')!r} reads {src.get('task')}.{src.get('output')}, "
             f"which is not a declared task output")

visiting, done = set(), set()


def visit(name, chain=()):
    if name in visiting:
        fail(f"task graph: cycle through {' -> '.join(chain + (name,))}")
        return
    if name in done or name not in tasks:
        return
    visiting.add(name)
    for dep in tasks[name].get("dependsOn") or []:
        visit(dep, chain + (name,))
    visiting.discard(name)
    done.add(name)


for name in tasks:
    visit(name)


def ancestors(name):
    seen, frontier = set(), list(tasks[name].get("dependsOn") or [])
    while frontier:
        cur = frontier.pop()
        if cur in seen or cur not in tasks:
            continue
        seen.add(cur)
        frontier += tasks[cur].get("dependsOn") or []
    return seen


# clustercheck runs first and installs nothing: every install task must sit behind it, so a
# cluster the Stack cannot support is rejected before anything is installed into it.
if "clustercheck" not in tasks:
    fail("StackTemplate: no clustercheck task")
else:
    if tasks["clustercheck"].get("dependsOn"):
        fail("task clustercheck: must not depend on anything; it runs first")
    for name in tasks:
        if name in ("clustercheck", "teardown"):
            continue
        if "clustercheck" not in ancestors(name):
            fail(f"task {name}: does not depend on clustercheck, so it can install "
                 f"before the cluster is checked")

# The controller races the containerd restart vNode triggers if it starts first: it must
# wait for vnodeready, not only for vnode.
if "controller" in tasks and "vnodeready" not in (tasks["controller"].get("dependsOn") or []):
    fail("task controller: must depend on vnodeready, so it starts after the containerd "
         "restart vNode triggers, not during it")

# --- Render the graph for the parameter variants ----------------------------------------------

defaults = {v: p["defaultValue"] for v, p in stack_params.items() if "defaultValue" in p}
# Required VCT-only parameters have no stack counterpart; the stack variants only need the
# stack's own parameters.
variants = {
    "defaults (python)": {},
    "chrome, egress none": {"warmPoolType": "chrome", "sandboxEgress": "none"},
    "calico forced, observability on": {"networkPolicyMode": "calico",
                                        "calicoObservability": "true",
                                        "serviceMonitor": "true"},
}


def kind_map(objs):
    out = {}
    for o in objs or []:
        md = o.get("metadata") or {}
        out.setdefault(o.get("kind"), {})[(md.get("namespace"), md.get("name"))] = o
    return out


for label, overrides in variants.items():
    values = dict(defaults)
    values.update(overrides)
    rendered_tasks, all_objs, bash_by_task = {}, [], {}
    for name, t in tasks.items():
        app = (t.get("app") or {}).get("template")
        rendered = render(app, values, f"[{label}] task {name}")
        if rendered is None:
            continue
        rendered_tasks[name] = rendered
        cfg = rendered["spec"]["config"]
        if (cfg.get("bash") or {}).get("script"):
            bash_by_task[name] = cfg["bash"]["script"]
        objs = render_app(rendered, values, name, f"[{label}] task {name}")
        all_objs += objs or []
    by_kind = kind_map(all_objs)

    # Exactly one sandbox type is offered per cluster, and a claim names a warm pool: the
    # chosen type needs a template and a pool, the pool must name that template, and the
    # template must run on vNode. A second pool or template would be dead weight a claim
    # could be pointed at by mistake.
    wtype = values["warmPoolType"]
    templates = by_kind.get("SandboxTemplate", {})
    pools = by_kind.get("SandboxWarmPool", {})
    if list(templates) != [(values["sandboxNamespace"], f"{wtype}-template")]:
        fail(f"[{label}] expected exactly the SandboxTemplate "
             f"{values['sandboxNamespace']}/{wtype}-template, found {sorted(templates)}")
    if list(pools) != [(values["sandboxNamespace"], f"{wtype}-pool")]:
        fail(f"[{label}] expected exactly the SandboxWarmPool "
             f"{values['sandboxNamespace']}/{wtype}-pool, found {sorted(pools)}")
    if templates and pools:
        tmpl = next(iter(templates.values()))
        pool = next(iter(pools.values()))
        ref = (pool.get("spec") or {}).get("sandboxTemplateRef", {}).get("name")
        if ref != f"{wtype}-template":
            fail(f"[{label}] warm pool {wtype}-pool references template {ref!r}, "
                 f"not {wtype}-template")
        pod_spec = ((tmpl.get("spec") or {}).get("podTemplate") or {}).get("spec") or {}
        if pod_spec.get("runtimeClassName") != "vnode":
            fail(f"[{label}] SandboxTemplate {wtype}-template does not run on the vnode "
                 f"RuntimeClass (found {pod_spec.get('runtimeClassName')!r})")
        if str((pool.get("spec") or {}).get("replicas")) != str(values["warmPoolReplicas"]):
            fail(f"[{label}] warm pool replicas {(pool.get('spec') or {}).get('replicas')!r} "
                 f"!= warmPoolReplicas {values['warmPoolReplicas']!r}")

    # The guardrails must fence sandboxes in, and the identity the README's client flow uses
    # must be able to claim and to tunnel to the router -- and must exist.
    if "ValidatingAdmissionPolicy" not in by_kind:
        fail(f"[{label}] no ValidatingAdmissionPolicy rendered; sandboxes are not fenced "
             f"to vNode by admission")
    agent_ns, agent_sa = values["agentNamespace"], values["agentServiceAccount"]
    grants = []
    for binding_kind in ("RoleBinding", "ClusterRoleBinding"):
        for (ns, bname), b in by_kind.get(binding_kind, {}).items():
            for subj in b.get("subjects") or []:
                if subj.get("kind") == "ServiceAccount" and subj.get("name") == agent_sa \
                        and subj.get("namespace") == agent_ns:
                    role_name = b["roleRef"]["name"]
                    for role_kind in ("Role", "ClusterRole"):
                        for (rns, rname), role in by_kind.get(role_kind, {}).items():
                            if rname == role_name and (role_kind == "ClusterRole" or rns == ns):
                                grants += role.get("rules") or []
    resources = {(tuple(r.get("resources") or []), tuple(r.get("verbs") or [])) for r in grants}

    def has(resource, verb):
        return any(resource in res and (verb in verbs or "*" in verbs) for res, verbs in resources)

    if not has("sandboxclaims", "create"):
        fail(f"[{label}] the agent identity ({agent_sa} in {agent_ns}) cannot create "
             f"sandboxclaims; the README client flow fails under the Stack's own RBAC")
    if not has("pods/portforward", "create"):
        fail(f"[{label}] the agent identity ({agent_sa} in {agent_ns}) cannot create "
             f"pods/portforward; the README client flow cannot tunnel to the Sandbox Router")
    sa_objects = {(md_ns, md_name) for (md_ns, md_name) in by_kind.get("ServiceAccount", {})}
    if (agent_ns, agent_sa) not in sa_objects:
        # The identity may be created imperatively, so it outlives the Stack: then a task's
        # script must create both the namespace and the service account, by those names.
        scripts = "\n".join(bash_by_task.values())
        # The names may reach the create command through a shell variable; what matters is
        # that a script creates a namespace / service account and that the rendered value
        # of the parameter is the name it uses.
        if "create namespace" not in scripts or agent_ns not in scripts:
            fail(f"[{label}] namespace {agent_ns} is bound by RBAC but never created: no "
                 f"Namespace object and no task script creates it")
        if "create serviceaccount" not in scripts or agent_sa not in scripts:
            fail(f"[{label}] service account {agent_sa} in {agent_ns} is bound by RBAC but "
                 f"never created: no ServiceAccount object and no task script creates it")

    # Teardown records what it could not delete, in a result ConfigMap the user can read,
    # instead of reporting success unconditionally.
    teardown_text = bash_by_task.get("teardown", "")
    if not teardown_text:
        mans = ((rendered_tasks.get("teardown") or {}).get("spec", {}).get("config", {})
                .get("manifests") or "")
        teardown_text = mans
    if "agent-sandbox-teardown-result" not in teardown_text:
        fail(f"[{label}] teardown does not record its result in "
             f"kube-system/agent-sandbox-teardown-result")

# --- README -----------------------------------------------------------------------------------

readme = (root / "README.md").read_text()
for needle in ("python-pool", "chrome-pool", STACK, TEMPLATE,
               str(defaults.get("agentNamespace", "")), str(defaults.get("sandboxNamespace", ""))):
    if needle and needle not in readme:
        fail(f"README.md: does not mention {needle!r}; the docs and the manifests disagree")

if errors:
    print(f"\n{len(errors)} failure(s)")
    sys.exit(1)
print("all checks passed")
CHECKS
