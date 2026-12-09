#!/usr/bin/env python3
"""Builds the GPU monitoring dashboard and writes it into two Apps.

One panel list, rendered twice:
  fleet   apps/06-dashboards.yaml, for the control plane Grafana. Has an instance variable and
          reads the fleet collector's metric names (k8s_job_failed_pods, k8s_node_condition_ready).
  tenant  apps/04-gpu-rules.yaml (between the GENERATED markers), for the per-cluster Grafana.
          Reads kube-state-metrics names (kube_job_status_failed, kube_node_status_condition).

The tenant TFLOP/s expression is also written as the recording rule gpu:tflops, between the
GENERATED RECORDING RULES markers of apps/04-gpu-rules.yaml, and the tenant panel reads that
series. The ClusterMAX audit checks gpu:tflops for freshness. The fleet panel keeps the inline
expression: the fleet Prometheus does not load the tenant rules.

Each dashboard JSON is also written to dashboards/gpu-monitoring-<variant>.json for review. Every "{{"
in the JSON is replaced by its unicode escape so it survives Platform's render of the App and
the Grafana chart's tpl, the same transformation Platform applies to its own bundled dashboards.

test-certified-manifests.sh fails when the committed Apps differ from this script's output.
"""
import json
import re
import sys
from pathlib import Path

root = Path(__file__).resolve().parent

# Dense FP16/BF16 tensor-core TFLOPS (FP32 accumulate, no sparsity) per dcgm-exporter modelName.
# The TFLOPs estimate is DCGM_FI_PROF_PIPE_TENSOR_ACTIVE * peak, the CoreWeave formula.
# Patterns match the NVML device name, with spaces or hyphens.
PEAK_TFLOPS = [
    ("H100.*(SXM|HBM3)", 989),
    ("H100.*NVL", 835),
    ("H100.*PCIe", 756),
    ("H200", 989),
    ("A100", 312),
    ("L40S", 362),
    ("L4$", 121),
    ("A10$", 125),
    ("GB200", 2500),
    ("B200", 2250),
]

VARIANTS = {
    "fleet": {
        "uid": "vcluster-gpu-monitoring",
        "title": "GPU Monitoring (fleet)",
        "sel": 'vcluster_platform_instance=~"$instance"',
        "group": "vcluster_platform_instance, Hostname, gpu, modelName",
        "node_group": "vcluster_platform_instance, Hostname",
        "variables": True,
        "job_failed": 'max by (vcluster_platform_instance, k8s_job_name) (k8s_job_failed_pods{vcluster_platform_instance=~"$instance", k8s_job_name=~"gpu-healthcheck-.*"})',
        "job_ok": 'max by (vcluster_platform_instance, k8s_job_name) (k8s_job_successful_pods{vcluster_platform_instance=~"$instance", k8s_job_name=~"gpu-healthcheck-.*"})',
        "node_notready": 'max by (vcluster_platform_instance, k8s_node_name) (k8s_node_condition_ready{vcluster_platform_instance=~"$instance"} == 0)',
        # The fleet collector ships counters through OTLP, and the fleet Prometheus appends _total.
        "counter_suffix": "_total",
    },
    "tenant": {
        "uid": "vcluster-gpu-monitoring-tenant",
        "title": "GPU Monitoring",
        "sel": "",
        "group": "Hostname, gpu, modelName",
        "node_group": "Hostname",
        "variables": False,
        "job_failed": 'max by (job_name) (kube_job_status_failed{job_name=~"gpu-healthcheck-.*"})',
        "job_ok": 'max by (job_name) (kube_job_status_succeeded{job_name=~"gpu-healthcheck-.*"})',
        "node_notready": 'max by (node) (kube_node_status_condition{condition="Ready", status="true"} == 0 and on (node) kube_node_status_capacity{resource="nvidia_com_gpu"} > 0)',
        "counter_suffix": "",
        "tflops_record": "gpu:tflops",
    },
}


def counter(v, name):
    return name + v["counter_suffix"]


def sel(v, extra=""):
    parts = [p for p in (v["sel"], extra) if p]
    return "{" + ", ".join(parts) + "}" if parts else ""


def tflops_expr(v):
    branches = []
    for pattern, peak in PEAK_TFLOPS:
        s = sel(v, f'modelName=~"NVIDIA[ -]{pattern}.*"' if not pattern.endswith("$") else f'modelName=~"NVIDIA[ -]{pattern[:-1]}"')
        branches.append(f"sum by ({v['group']}) (DCGM_FI_PROF_PIPE_TENSOR_ACTIVE{s}) * {peak}")

    return "\n or ".join(branches)


def unknown_model_expr(v):
    known = "|".join(f"NVIDIA[ -]{p[:-1] if p.endswith('$') else p + '.*'}" for p, _ in PEAK_TFLOPS)
    s = sel(v, f'modelName!~"{known}"')
    return f"count by ({v['group']}) (DCGM_FI_DEV_GPU_TEMP{s})"


def panels(v):
    g = v["group"]
    legend = "{{Hostname}} gpu{{gpu}}" if not v["variables"] else "{{vcluster_platform_instance}} {{Hostname}} gpu{{gpu}}"
    ts = lambda title, expr, unit, desc="": {"type": "timeseries", "title": title, "description": desc, "fieldConfig": {"defaults": {"unit": unit}}, "targets": [{"expr": expr, "legendFormat": legend, "refId": "A"}]}
    return [
        ts("TFLOP/s estimate per GPU", v.get("tflops_record") or tflops_expr(v), "none",
           "DCGM_FI_PROF_PIPE_TENSOR_ACTIVE multiplied by the GPU model's peak dense FP16/BF16 tensor TFLOPS (H100 SXM 989, H100 PCIe 756, H200 989, A100 312, L40S 362, L4 121, A10 125, B200 2250, GB200 2500). Rough; not MFU."),
        {"type": "stat", "title": "GPUs with no TFLOPS reference", "description": "GPU models missing from the peak table. Add them to render-dashboards.py.",
         "targets": [{"expr": unknown_model_expr(v), "legendFormat": "{{modelName}}", "refId": "A"}], "options": {"reduceOptions": {"calcs": ["lastNotNull"]}}},
        ts("SM active (DCGM_FI_PROF_SM_ACTIVE)", f"DCGM_FI_PROF_SM_ACTIVE{sel(v)}", "percentunit"),
        ts("SM occupancy (DCGM_FI_PROF_SM_OCCUPANCY)", f"DCGM_FI_PROF_SM_OCCUPANCY{sel(v)}", "percentunit"),
        ts("Tensor pipe active (DCGM_FI_PROF_PIPE_TENSOR_ACTIVE)", f"DCGM_FI_PROF_PIPE_TENSOR_ACTIVE{sel(v)}", "percentunit"),
        ts("GPU utilization", f"DCGM_FI_DEV_GPU_UTIL{sel(v)}", "percent"),
        ts("ECC single-bit volatile errors (1h)", f"increase({counter(v, 'DCGM_FI_DEV_ECC_SBE_VOL_TOTAL')}{sel(v)}[1h])", "none"),
        ts("ECC double-bit volatile errors (1h)", f"increase({counter(v, 'DCGM_FI_DEV_ECC_DBE_VOL_TOTAL')}{sel(v)}[1h])", "none"),
        ts("PCIe replays per 10m", f"increase({counter(v, 'DCGM_FI_DEV_PCIE_REPLAY_COUNTER')}{sel(v)}[10m])", "none"),
        ts("Last XID error", f"DCGM_FI_DEV_XID_ERRORS{sel(v)}", "none", "79 means the GPU fell off the bus."),
        ts("NVLink RX bytes/s", f"DCGM_FI_PROF_NVLINK_RX_BYTES{sel(v)}", "Bps"),
        ts("NVLink TX bytes/s", f"DCGM_FI_PROF_NVLINK_TX_BYTES{sel(v)}", "Bps"),
        ts("PCIe RX bytes/s", f"DCGM_FI_PROF_PCIE_RX_BYTES{sel(v)}", "Bps"),
        ts("PCIe TX bytes/s", f"DCGM_FI_PROF_PCIE_TX_BYTES{sel(v)}", "Bps"),
        ts("GPU temperature", f"DCGM_FI_DEV_GPU_TEMP{sel(v)}", "celsius"),
        ts("GPU memory temperature", f"DCGM_FI_DEV_MEMORY_TEMP{sel(v)}", "celsius"),
        ts("Power draw", f"DCGM_FI_DEV_POWER_USAGE{sel(v)}", "watt"),
        ts("Framebuffer used", f"DCGM_FI_DEV_FB_USED{sel(v)}", "mbytes"),
        {"type": "table", "title": "Active health checks: failed runs", "description": "Jobs named gpu-healthcheck-* with a failed pod. Details are in the gpu-healthcheck-* ConfigMaps of the monitoring namespace.",
         "targets": [{"expr": v["job_failed"], "format": "table", "instant": True, "refId": "A"}]},
        {"type": "table", "title": "Active health checks: successful runs",
         "targets": [{"expr": v["job_ok"], "format": "table", "instant": True, "refId": "A"}]},
        {"type": "table", "title": "GPU nodes NotReady",
         "targets": [{"expr": v["node_notready"], "format": "table", "instant": True, "refId": "A"}]},
    ]


def dashboard(name, v):
    ps = []
    x = y = 0
    for i, p in enumerate(panels(v)):
        w = 24 if p["type"] == "table" or i == 0 else 12
        h = 8
        if x + w > 24:
            x, y = 0, y + h
        p = dict(p, id=i + 1, gridPos={"x": x, "y": y, "w": w, "h": h}, datasource={"type": "prometheus", "uid": "${datasource}"})
        for t in p["targets"]:
            t["datasource"] = {"type": "prometheus", "uid": "${datasource}"}
        ps.append(p)
        x += w
        if x >= 24:
            x, y = 0, y + h
    variables = [{"name": "datasource", "type": "datasource", "query": "prometheus", "label": "Datasource", "hide": 0}]
    if v["variables"]:
        variables.append({"name": "instance", "type": "query", "label": "Cluster", "datasource": {"type": "prometheus", "uid": "${datasource}"},
                          "query": "label_values(DCGM_FI_DEV_GPU_TEMP, vcluster_platform_instance)", "refresh": 2, "includeAll": True, "multi": True, "allValue": ".*"})
    return {
        "uid": v["uid"], "title": v["title"], "tags": ["fleet-observability", "gpu"], "editable": True,
        "timezone": "browser", "schemaVersion": 39, "refresh": "1m", "time": {"from": "now-6h", "to": "now"},
        "templating": {"list": variables}, "panels": ps,
        "description": "GPU utilization, error and health fields from dcgm-exporter and the active health-check Jobs. Shipped by the Fleet Observability certified Stack.",
    }


def escaped(d):
    return json.dumps(d, separators=(",", ":")).replace("{{", "\\u007b\\u007b")


def configmap(name, key, body, namespace_expr):
    return (
        "      apiVersion: v1\n"
        "      kind: ConfigMap\n"
        "      metadata:\n"
        f"        name: {name}\n"
        f"        namespace: {namespace_expr}\n"
        "        labels:\n"
        '          grafana_dashboard: "1"\n'
        "          app.kubernetes.io/part-of: fleet-observability-stack\n"
        "      data:\n"
        f"        {key}: |-\n"
        f"          {body}\n"
    )


def recording_rules(v):
    expr = "\n".join("                  " + line for line in tflops_expr(v).splitlines())
    return (
        f"              - record: {v['tflops_record']}\n"
        "                expr: |-\n"
        f"{expr}\n"
    )


def replace_between(text, begin, end, block, path):
    if begin not in text or end not in text:
        sys.exit(f"{path}: GENERATED markers missing")
    head, rest = text.split(begin, 1)
    _, tail = rest.split(end, 1)
    return head + begin + block + end + tail


FLEET_APP = '''# GENERATED by render-dashboards.py. Do not edit by hand.
#
# The GPU monitoring dashboard for the control plane Grafana that the host Stack installs. A
# ConfigMap labeled grafana_dashboard in the Platform namespace, which the bundled Grafana's
# sidecar provisions. Reads the fleet datasource (every cluster) with a cluster variable. The
# per-cluster copy of the same dashboard ships in apps/04-gpu-rules.yaml for the tenant Grafana.
apiVersion: management.loft.sh/v1
kind: App
metadata:
  name: fleet-observability-dashboards
  labels:
    app.kubernetes.io/part-of: fleet-observability-stack
  annotations:
    vcluster.com/certified: "true"
spec:
  displayName: Fleet Observability - GPU Monitoring Dashboard
  description: The GPU monitoring dashboard for the fleet Grafana (TFLOP/s estimate, SM activity, ECC, PCIe, NVLink, temperatures, health-check results).
  defaultNamespace: vcluster-platform
  config:
    manifests: |-
{body}'''


def main():
    fleet = dashboard("fleet", VARIANTS["fleet"])
    tenant = dashboard("tenant", VARIANTS["tenant"])
    (root / "dashboards" / "gpu-monitoring-fleet.json").write_text(json.dumps(fleet, indent=2) + "\n")
    (root / "dashboards" / "gpu-monitoring-tenant.json").write_text(json.dumps(tenant, indent=2) + "\n")

    fleet_app = FLEET_APP.format(body=configmap("fleet-observability-dashboard-gpu", "gpu-monitoring.json", escaped(fleet), "{{ .Release.Namespace }}"))
    tenant_block = configmap("fleet-observability-dashboard-gpu", "gpu-monitoring.json", escaped(tenant), "{{ .Release.Namespace }}")
    tenant_block = "      ---\n" + tenant_block

    rules_path = root / "apps" / "04-gpu-rules.yaml"
    new_rules = replace_between(rules_path.read_text(), "              # BEGIN GENERATED RECORDING RULES (render-dashboards.py)\n",
                                "              # END GENERATED RECORDING RULES\n", recording_rules(VARIANTS["tenant"]),
                                "apps/04-gpu-rules.yaml")
    new_rules = replace_between(new_rules, "      # BEGIN GENERATED DASHBOARD (render-dashboards.py)\n",
                                "      # END GENERATED DASHBOARD\n", tenant_block, "apps/04-gpu-rules.yaml")

    check = len(sys.argv) > 1 and sys.argv[1] == "--check"
    outputs = {root / "apps" / "06-dashboards.yaml": fleet_app, rules_path: new_rules}
    stale = [p for p, text in outputs.items() if not p.exists() or p.read_text() != text]
    if check:
        if stale:
            print("out of date, run render-dashboards.py: " + ", ".join(str(p.relative_to(root)) for p in stale), file=sys.stderr)
            sys.exit(1)
        return
    for p, text in outputs.items():
        p.write_text(text)
        print(f"wrote {p.relative_to(root)} ({len(text)} bytes)")


if __name__ == "__main__":
    main()
