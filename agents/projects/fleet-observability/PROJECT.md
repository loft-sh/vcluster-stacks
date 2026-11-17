# Fleet Observability as a Stack, ClusterMAX standards

Local working copy of the Linear project, written so agents and people can iterate on it here
and sync back to Linear deliberately. Pulled 2026-11-17. The Linear page stays the record of
decisions; this file is the working surface.

| | |
| --- | --- |
| Linear project | [P-ENGAPPS-1505](https://linear.app/loft/project/fleet-observability-as-a-stack-clustermax-standards-49be5a00cb70/overview) |
| Status, priority | In Progress, Urgent |
| Initiative | ClusterMax Alpha - Jan 4 |
| Lead, team | Joel Zedd, Apps (ENGAPPS). Members: Joel Zedd, Ryan Swanson |
| Teams on the project | Apps, Product, Quality, Product Design, Docs |
| Started | 2026-10-29, no target date |
| Slack | project channel C0AS2GWK1JQ |
| Code | `certified-stacks/fleet-observability` in loft-sh/vcluster-stacks, branch `engapps-1193` |
| Delivery | Stack PR to loft-sh/vcluster-stacks: the stack directory plus the `validate.yml` step only. `agents/` goes to loft-sh/ai-agents in a separate PR later (worktree branch `engapps-1193-clustermax-agents` until then). |
| Implementation issue | [ENGAPPS-1193](issues/ENGAPPS-1193.md) Backend Implementation |
| Split out | [NVSentinel in Cordon Mode](https://linear.app/loft/project/nvsentinel-in-cordon-mode-37f61124b482/overview) (P-ENGAPPS-1543, 2026-11-05) |
| Related projects | Observability: Alerting, expanded metrics, follow ups. Observability: Tenant Facing Metrics |

## Motivation

- Fleet Observability shipped, but without a streamlined "easy mode, batteries included" way
  to put it in place. Stacks are that way.
- The ClusterMAX evaluation (SemiAnalysis) is coming. We need to close as many gaps as
  possible against their Monitoring criteria: https://www.clustermax.ai/criteria/monitoring.
  Internal notes: Notion page "ClusterMAXX vCluster".

## Goals

**Must have**

- Stack-ify every Fleet Observability piece.
- Close the gaps for the ClusterMAX evaluation.

**Nice to have**

- Nothing listed yet.

**Explicitly out of scope**

- "Automatic" remediations and job visibility the ClusterMAX evaluators look for. Tied to later
  work (vMetal, Slurm via CRDs).
- NVSentinel cordon mode (defaults, parameters, drain, reboot, replace). Tracked in the
  NVSentinel in Cordon Mode project.
- Predictive failure detection (ClusterMAX Monitoring: "ML models that forecast component
  failures before they occur").
- Driver and library version consistency across nodes, and fan speed monitoring (ClusterMAX
  Reliability). The version line goes with the `cmax` version check. Fan speed comes from the
  BMC, so it is machine-layer work (vMetal or NICo).

## Local decision: NVSentinel is out of this POC

On 2026-11-17 the NVSentinel task, the cert-manager task that only existed for NVSentinel's
MongoDB TLS, their parameters, alert rules, dashboard panels, tests and docs were removed from
the local stack. The GPU Stack now ends at the Fleet Intelligence Agent, the GPU rules and the
health checks.

Decision confirmed on 2026-11-17: the Linear project lists NVSentinel cordon mode under
"Explicitly out of scope", so NVSentinel is fully out of this POC. If the NVSentinel in Cordon
Mode project wants the Stack to install it, that is a task to add in that project, on top of
this base. What was removed, for reference:

- `stacktemplate-gpu-cluster.yaml`: tasks `certmanager` and `nvsentinel`; parameters
  `nvsentinelCordon`, `nvsentinelDryRun`, `nvsentinelStorageClass`, `nvsentinelStorageSize`,
  `janitorProvider`, `certManagerManaged`, `nvsentinelVersion`.
- `apps/07-cert-manager.yaml` and `apps/02-skip-cert-manager.yaml` (deleted).
- `apps/04-gpu-rules.yaml`: alerts `NvsentinelHealthEvent`, `GpuNodeQuarantined`,
  `NvsentinelBreakerTripped`.
- `render-dashboards.py`: the four NVSentinel panels (active health events, quarantined nodes,
  time to cordon, circuit breaker). Dashboards regenerated, 21 panels each.
- `test-certified-manifests.sh`: the bundled `nvsentinel` template entry and the cordon-mode
  invariant block.
- README: the NVSentinel cordon mode section, its parameters, handover and limitation bullets.
  A new Known limitation says the Stack does not cordon on passive GPU faults.

The updated manifests were applied to the sandbox Platform the same day, and the StackInstance
of `engapps-1193-gpu` pruned the `certmanager` and `nvsentinel` tasks. Leftovers (namespaces,
MongoDB PVCs, cert-manager CRDs) are listed in the session notes, not deleted.

## Supported cluster types

All. Shared Nodes is of lowest relative importance.

## ClusterMAX requirements

Source: https://www.clustermax.ai/criteria/monitoring

**Covered by the prototype**

- Grafana pre-installed per GPU cluster, high-level and low-level views. Cluster users can add
  dashboards and alerts (Editor role).
- Standard Kubernetes exporters in the `monitoring` namespace: node-exporter,
  kube-state-metrics, DCGM exporter. (Open Linear comment on this line.)
- DCGM fields the evaluators name: SM active, SM occupancy, ECC SBE and DBE, NVLink RX and TX,
  PCIe replays.
- Alert rules per cluster: XID, ECC, PCIe, temperature, NotReady, cordon. Alertmanager on,
  optional webhook. (Open Linear comment.)
- Active health checks: weekly `dcgmi diag -r 3` and nccl-tests on idle GPU nodes, gpu-burn and
  `ib_write_bw` behind switches, results as node labels, cordon on failure. (Open Linear comment.)
- TFLOPs panel on the ClusterMAX dashboard, fleet and per cluster.

**Moved out with NVSentinel**

- Automatic cordon on GPU fault (12 s from injected fault to cordon) and the time-to-cordon
  panel. Delivered by the NVSentinel in Cordon Mode project, not by this stack.

**To do**

| Gap | Issue |
| --- | --- |
| Fleet-level alerting, rules evaluated on the control plane cluster | [ENGAPPS-1158](issues/ENGAPPS-1158.md) |
| Remaining health checks (pairwise `ib_write_bw`, nvbandwidth, TinyMeg2, Megatron) and a results exporter | [ENGAPPS-1162](issues/ENGAPPS-1162.md) |
| Affected jobs and scheduler state on dashboards | [ENGAPPS-1163](issues/ENGAPPS-1163.md) |
| Log collection (pod logs, dmesg, syslog), document at minimum | [ENGAPPS-1161](issues/ENGAPPS-1161.md) |
| Metrics silently not stored, so dashboards show data at all | [ENGAPPS-1155](issues/ENGAPPS-1155.md) |
| Correct GPU counts on the bundled dashboard | [ENGAPPS-1165](issues/ENGAPPS-1165.md) |
| `ncu` profiling for non-root users | [ENGAPPS-1223](issues/ENGAPPS-1223.md) |
| Passive health signals ClusterMAX names (CPU memory ECC, link flaps, SXID, NVLink state, network error counters) | [ENGAPPS-1224](issues/ENGAPPS-1224.md) |

**Engineering follow-ups from the prototype, not ClusterMAX**

| Follow-up | Issue |
| --- | --- |
| Bundled GPU Operator template: DCGM fields, ServiceMonitor switch, `dcgm.env` | [ENGAPPS-1157](issues/ENGAPPS-1157.md) |
| Collector gaps: kubelet and cAdvisor on shared-node clusters, stale endpoint after Secret refresh | [ENGAPPS-1160](issues/ENGAPPS-1160.md) |
| Run:ai Stack collision: two kube-prometheus-stack installs in `monitoring` | [ENGAPPS-1164](issues/ENGAPPS-1164.md) |
| Enable the observability integration and Stack defaults on new clusters automatically | [ENGAPPS-1166](issues/ENGAPPS-1166.md) |
| Shared-node clusters cannot reach a ClusterIP connector without a DNS mapping | [ENGAPPS-1167](issues/ENGAPPS-1167.md) |

## The prototype as it stands locally

Three StackTemplates and one bundled VirtualClusterTemplate, plus examples. README in the stack
folder covers install, parameters, verification and removal.

| Resource | Destination | What it does |
| --- | --- | --- |
| `fleet-observability-host` | control plane cluster | Prometheus backend, observability connector Secret, Grafana, fleet ClusterMAX dashboard. Installed once. |
| `fleet-observability-cluster` | any cluster | The collector. |
| `fleet-observability-gpu-cluster` | a cluster with GPU nodes | Collector, GPU Operator with DCGM (inline Argo CD spec), readiness gates, Fleet Intelligence Agent, kube-prometheus-stack in `monitoring` with GPU alert rules and the tenant ClusterMAX dashboard, weekly health checks. Switches: `tenantMonitoring`, `healthChecks`, `cordonOnFailure`, `driverPreinstalled`. |
| `fleet-observability-tenant` | creates a cluster | Shared-node cluster with the three blocks (`integrations.observability`, `integrations.argoCD`, one `deploy.stacks` entry) and a `gpu` switch. No Stack parameters passed, so Stack defaults reach every cluster now and after upgrades. |

GPU Stack task graph after the removal:

```
monitoring ─┬─> gpuoperator ─> gpuready ─> dcgmready ─┬─> fleetagent
collector   │                                        ├─> gpurules   (also after monitoring)
            └────────────────────────────────────────┴─> healthchecks
```

Files: `stacktemplate-*.yaml`, `virtualclustertemplate.yaml`, `apps/00-connector.yaml`,
`apps/01-gpu-gate.yaml`, `apps/02-skip-monitoring.yaml`, `apps/03-kube-prometheus-stack.yaml`,
`apps/04-gpu-rules.yaml`, `apps/05-health-checks.yaml`, `apps/06-dashboards.yaml`,
`dashboards/`, `render-dashboards.py`, `example/`, `min-platform-version`,
`test-certified-manifests.sh`.

**Decisions**

- Stack tasks reuse the bundled Argo CD templates, so Argo CD stays required. The GPU Operator
  is the exception: its Argo CD spec is inline because the bundled template cannot take the
  extra DCGM fields (ENGAPPS-1157 would let the Stack reference it again).
- kube-prometheus-stack is installed in each GPU cluster, not on the fleet backend. The fleet
  Grafana cannot evaluate alert rules yet (ENGAPPS-1158), and the ClusterMAX evaluators look
  in `monitoring`.
- `render-dashboards.py` generates the ClusterMAX dashboard from one source, a fleet variant and
  a tenant variant.
- Multiple tenants: the platform admin owns the stack, including collectors in tenant clusters.
  Tenant-owned collectors are not planned. Tenant admins get a scoped Fleet Observability page
  after loft-enterprise#9016 (ENGPLAT-1333). Datasource metadata isolation is deferred
  (ENGPLAT-1334). Tenant label still open (Open question 2).

**Verified on 2026-11-17 (sandbox, Platform 5.0.0-rc.7, vCluster 0.38.0-alpha.7)**

- Host Stack on a GKE control plane cluster, Argo CD self-hosted, LoadBalancer connector.
- Cluster `engapps-1193-gpu` from the manual-nodes example template, one Shadeform H100 joined
  as a private node through the Platform-proxied join URL. Stack Healthy about 13 minutes
  after the join; metrics flowing to the fleet gateway with zero refused.
- Seen and worth knowing: tasks with `wait: true` report Failed with "error is withheld because
  it can quote the value of a password parameter" while pods are Pending before a node joins.
  The app-instance controller retries four times, five minutes apart, and heals on its own.
  With embedded etcd the collector scrapes a `vcluster-kine` job that returns 404 every 30 s.

**Known mismatch**

- The README says `fleet-observability-tenant` has a `privateNodes` switch. The template only
  has `gpu` and is shared nodes only; private nodes use the example templates. Fix the README
  or add the switch.

## Open questions

For engineering kickoff and handoff.

1. **One connector per tenant (DT layout).** DT gives each tenant its own observability
   connector and gateway because tenants sit on separate VLANs (Oleg, #proj-multi-tenant-platform,
   2026-10-22). The host Stack today installs once into `p-default` on `loft-cluster` and refuses
   a second fleet default connector (`apps/00-connector.yaml` pre-install check). Ask: size
   "per-tenant host installs as a supported mode" (host StackInstance per tenant, each with its
   own `connectorId`, destination not fixed to `p-default` and `loft-cluster`). Fallback if too
   large: document that per-tenant connector setups use the bundled Argo CD templates directly,
   outside the Stack, under Known limits.
2. **Tenant label on metrics.** Sean (09-28, #proj-observability-monitoring-and-alerting):
   isolation already holds because project and cluster names are tenant-prefixed, but a
   dedicated tenant label would make tenant-scoped queries and dashboards simpler. Unanswered.
   Options: add it now (collector resource attributes or gateway-side enrichment), or defer until
   a tenant-scoped dashboard needs it. Related: Observability: Tenant Facing Metrics.
3. **Removal policy** (from the prototype, recommend yes on all three):
   1. Block host Stack removal while any cluster collectors remain enrolled?
   2. Retain historical metrics on removal until a separately authorized purge?
   3. Have product and security define the retention period and purge approval before v1?

## Status notes

- **2026-10-20, before the prototype.** Fleet Observability had no install order: seven separate
  Argo CD templates (cert-manager, Gateway API, GPU Operator, observability backend, collector,
  NVSentinel, DCGM exporter) relying on Argo CD retries (CE-89). NVSentinel never cordoned
  (bundled template ships `dryRun: true`, `enableFaultQuarantine: false`).
- **2026-11-05.** NVSentinel cordon work split into its own project.
- **2026-11-16.** ENGAPPS-1223 (ncu profiling) and ENGAPPS-1224 (passive signals) filed.
- **2026-11-17.** NVSentinel removed from the local POC (see above). End-to-end run on the
  sandbox with a private H100 node passed.

## Issue index

Every issue in the project, mirrored one file each under `issues/`. The repo's `.gitignore`
ignores any `issues` directory, so the mirror stays local by default. Gaps are also tracked per
ClusterMAX check in `agents/clustermax/coverage/fleet-observability.md`.

| Issue | Title | Status | Milestone |
| --- | --- | --- | --- |
| [ENGAPPS-1193](issues/ENGAPPS-1193.md) | Backend Implementation for Fleet Observability as a Stack | Backlog | QA Ready (Test Plan Due) |
| [ENGAPPS-1155](issues/ENGAPPS-1155.md) | Bundled Observability connector: default the metrics-backend client cert and surface write failures | Backlog | |
| [ENGAPPS-1157](issues/ENGAPPS-1157.md) | Bundled GPU Operator template: DCGM fields, ServiceMonitor switch, dcgm.env | Backlog | |
| [ENGAPPS-1158](issues/ENGAPPS-1158.md) | Fleet-level alerting: service identity for the query proxy, rules and Alertmanager on the fleet backend | Backlog | |
| [ENGAPPS-1160](issues/ENGAPPS-1160.md) | Collector gaps: kubelet/cAdvisor on shared-node clusters, stale endpoint after Secret refresh | Backlog | |
| [ENGAPPS-1161](issues/ENGAPPS-1161.md) | Document log collection (pod logs, no dmesg/syslog, no bundled backend) | Backlog | |
| [ENGAPPS-1162](issues/ENGAPPS-1162.md) | Remaining ClusterMAX health checks and a results exporter | Backlog | |
| [ENGAPPS-1163](issues/ENGAPPS-1163.md) | Job accounting and scheduler state on dashboards | Backlog | |
| [ENGAPPS-1164](issues/ENGAPPS-1164.md) | Run:ai Stack collision: two kube-prometheus-stack installs in monitoring | Backlog | |
| [ENGAPPS-1165](issues/ENGAPPS-1165.md) | Check bundled GPU dashboard for double-counted GPUs (FIA + DCGM) | Backlog | |
| [ENGAPPS-1166](issues/ENGAPPS-1166.md) | Enable observability integration and stack defaults on new clusters automatically | Backlog | |
| [ENGAPPS-1167](issues/ENGAPPS-1167.md) | Shared-node clusters cannot reach a ClusterIP connector without a DNS mapping | Backlog | |
| [ENGAPPS-1223](issues/ENGAPPS-1223.md) | feat: enable GPU profiling for non-root users in the GPU stack (ncu) | Backlog | |
| [ENGAPPS-1224](issues/ENGAPPS-1224.md) | feat: add the passive health signals ClusterMAX names to the GPU stack (panels and alerts) | Backlog | |
| [ENGAPPS-1194](issues/ENGAPPS-1194.md) | Get Sign-Off for Design Doc (optional) | Backlog | Design Sign-off |
| [ENGAPPS-1195](issues/ENGAPPS-1195.md) | Finalize initial design doc | Backlog | Eng Design Ready (Test Plan Can Start) |
| [ENGAPPS-1196](issues/ENGAPPS-1196.md) | Kick-off Meeting | Backlog | Project Kickoff Complete |
| [ENGAPPS-1197](issues/ENGAPPS-1197.md) | Add Feature Flag | Backlog | QA Ready (Test Plan Due) |
| [ENGAPPS-1198](issues/ENGAPPS-1198.md) | Quality Checks (+ ClusterMAXX Tweaks + NVSentinel in Cordon Mode) | Canceled | |
| [ENGAPPS-1199](issues/ENGAPPS-1199.md) | Add Automated tests (+ ClusterMAXX Tweaks + NVSentinel in Cordon Mode) | Canceled | |
| [ENGUI-2670](issues/ENGUI-2670.md) | UI Mockups | Backlog | UI Design Ready |
| [ENGUI-2671](issues/ENGUI-2671.md) | Frontend implementation | Backlog | QA Ready (Test Plan Due) |
| [ENGQA-2023](issues/ENGQA-2023.md) | Quality sign-off | Backlog | QA Complete |
| [ENGQA-2024](issues/ENGQA-2024.md) | Test plan | Backlog | QA Ready (Test Plan Due) |
| [ENGQA-2027](issues/ENGQA-2027.md) | Test plan review | Backlog | QA Ready (Test Plan Due) |
| [ENGQA-2028](issues/ENGQA-2028.md) | Test plan handover | Backlog | QA Ready (Test Plan Due) |
| [DOC-1884](issues/DOC-1884.md) | External Docs | Other Projects Backlog, High | Feature Sign Off |
| [PM-76](issues/PM-76.md) | User Stories | Backlog | Product Deliverables |
| [PM-77](issues/PM-77.md) | Project Overview Complete | Backlog | Product Deliverables |

Milestones, all at 0%: Product Deliverables, Project Kickoff Complete, Eng Design Ready (Test
Plan Can Start), UI Design Ready, Design Sign-off, QA Ready (Test Plan Due), QA Complete,
Feature Sign Off.

## Agent layout

Pattern: file-system-based agents (Cole Medin's note, after Vercel Eve). The agent is a folder of
markdown and small scripts, one subfolder per primitive, discovered by convention. Agents hand
off through markdown in `handoffs/`. The ClusterMAX requirement tree is stack-agnostic and lives
beside the projects so later stacks and tickets reuse it.

```
agents/
  README.md, instructions/, skills/, tools/, subagents/, evals/
  clustermax/            checks/<page>/<section>/<item>.md, probes/, suites/, coverage/, criteria/
  projects/fleet-observability/
    PROJECT.md           this file
    issues/              one markdown per Linear issue (gitignored)
    handoffs/            initial.md, prompts.md, linear-drafts.md
    reports/             clustermax-run.sh output (gitignored)
```

Suite for this stack: `agents/clustermax/suites/fleet-observability-regression.yaml`. Coverage:
`agents/clustermax/coverage/fleet-observability.md` (generated). Order of work for a change:
requirement-intake -> stack-author -> verifier -> clustermax-auditor -> docs-writer -> linear-sync.

## Sources

- Linear project P-ENGAPPS-1505 and its issues, read 2026-11-17.
- NVSentinel in Cordon Mode, P-ENGAPPS-1543.
- File-system-based agents: https://github.com/coleam00/cole-medin-knowledge-base/blob/main/concepts/file-system-based-agents.md
- ClusterMAX Monitoring criteria: https://www.clustermax.ai/criteria/monitoring
- Stack README: `certified-stacks/fleet-observability/README.md`
