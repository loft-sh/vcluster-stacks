# Fleet Observability Certified Stack

Installs vCluster Platform Fleet Observability as Stacks: once on the control plane cluster that runs Platform, and once per cluster. Clusters created from the bundled tenant template report metrics from first boot. A GPU variant adds the NVIDIA exporters the bundled GPU dashboards read, tenant-level monitoring and alerting in a `monitoring` namespace, and weekly active GPU health checks on idle nodes.

Needs vCluster Platform 5.1.0 or later and vCluster 0.38 or later. Some GPU and retention behavior also needs ENGAPPS-1292 (see Requirements). Both carry credential delivery: a cluster whose `vcluster.yaml` sets `integrations.observability` fetches a scoped metrics-writer key from Platform and writes it as the `metrics-writer` Secret in its `observability` namespace. The collector mounts that Secret. Nothing in this Stack handles keys by hand.

## Architecture

```
control plane cluster (loft-cluster)                     cluster (shared or private nodes)
┌──────────────────────────────────────────────┐        ┌─────────────────────────────────────┐
│ fleet-observability-host StackInstance       │        │ fleet-observability-cluster         │
│                                              │        │   or -gpu-cluster StackInstance     │
│  backend    Prometheus (OTLP sink, mTLS)     │  OTLP  │                                     │
│  connector  Secret -> Platform reconciles    │<───────│  collector  otel-daemon, otel-deploy│
│             write gateway + query proxy      │        │             reads metrics-writer    │
│  grafana    Grafana at <platform>/grafana/   │        │  gpuoperator, gpuready, dcgmready,  │
│                                              │        │  fleetagent              (GPU only) │
└──────────────────────────────────────────────┘        └─────────────────────────────────────┘
```

Three StackTemplates and one VirtualClusterTemplate:

| Resource | Destination | What it does |
| --- | --- | --- |
| `fleet-observability-host` | the control plane cluster that runs Platform | Prometheus backend, observability connector Secret, Grafana. Install once. |
| `fleet-observability-cluster` | a cluster | The cluster collector. |
| `fleet-observability-gpu-cluster` | a cluster with GPU nodes | The collector plus NVIDIA GPU Operator (dcgm-exporter with pod attribution and extra DCGM fields), readiness gates, Fleet Intelligence Agent, kube-prometheus-stack with GPU alert rules in `monitoring`, and weekly active health checks. |
| `fleet-observability-tenant` | creates a cluster | A cluster with both integrations set and the matching Stack installed through `deploy.stacks`. Two switches: `privateNodes` (shared nodes on the control plane cluster, or a private-nodes cluster that waits for nodes) and `gpu` (collector only, or collector plus the GPU exporters). Copy it and set your defaults. |

The Argo CD tasks reference ArgoCDApplicationTemplates that Platform bundles: `fleet-observability-prometheus`, `fleet-observability-grafana`, `cluster-collector`, `nvidia-gpu-operator`, `fleet-intelligence-agent`. The GPU Operator task passes parameters only: the driver switch and pin, the kernel module ConfigMap for `profilingForAllUsers`, per-pod attribution on dcgm-exporter and its ServiceMonitor. The DCGM field list, including the nine utilization and error fields the GPU rules and dashboards read, is the bundled template's default. The Stacks add ordering, a shared parameter set, the connector Secret, the readiness gates, tenant monitoring and the health checks. The Apps in `apps/` run either the Platform image (connector, gate, health-check dispatcher) or a chart (kube-prometheus-stack).

## Requirements

- vCluster Platform 5.1.0 or later with an Enterprise license that includes Fleet Observability. The GPU Stack also requires ENGAPPS-1292 in the bundled GPU Operator template for the driver ConfigMap parameter and DCGM fields. The host Stack's retained Prometheus PVC requires its bundled Prometheus template change from the same work. Confirm those changes are in the installed 5.1 build before using either behavior. Fleet Observability is off on Platforms backed by embedded Kubernetes.
- The Argo CD integration enabled, with an Argo CD connector registered on the control plane cluster and on every cluster that installs a Stack. The Argo CD project must permit the Prometheus, Grafana and NVIDIA chart sources and the destination namespaces (`vcluster-platform`, `observability`, `gpu-operator`, `fleet-intelligence`).
- A LoadBalancer provider on the control plane cluster, unless every cluster runs on shared nodes of that same control plane cluster. Platform resolves the delivered gateway endpoint to the in-cluster Service name only for shared-node clusters it hosts itself; private nodes and clusters on other control plane clusters need the `LoadBalancer` connector.
- Platform installed in `vcluster-platform` with the control plane cluster registered as `loft-cluster` and a `default` project. The bundled Prometheus and Grafana templates create AppInstances in `p-default` for `loft-cluster`.
- vCluster 0.38 or later for clusters that install the cluster Stacks.
- GPU variant: nodes with NVIDIA GPUs. Outbound access from clusters to `nvcr.io`, `ghcr.io` and Docker Hub, and to the prometheus-community chart repository.

## Files

| File | Purpose |
| --- | --- |
| `stacktemplate-host.yaml` | Control plane cluster Stack. |
| `stacktemplate-cluster.yaml` | Collector-only cluster Stack. |
| `stacktemplate-gpu-cluster.yaml` | Collector, GPU exporters, tenant monitoring and health checks. Its `collector` task is identical to the collector-only Stack. |
| `virtualclustertemplate.yaml` | Bundled tenant template with the `privateNodes` and `gpu` switches. |
| `apps/00-connector.yaml` | App: the connector Secret, a pre-install check that refuses a second fleet default, a pre-delete check that refuses removal while clusters are enrolled, and a ConfigMap the Stack reads as outputs. |
| `apps/01-gpu-gate.yaml` | App: readiness gate Job, adapted from the community NVIDIA GPU Operator stack. |
| `apps/02-skip-monitoring.yaml` | App: marker ConfigMap for the monitoring tasks when their switch is off. |
| `apps/03-kube-prometheus-stack.yaml` | App: kube-prometheus-stack chart for the tenant's `monitoring` namespace. |
| `apps/04-gpu-rules.yaml` | App: the GPU PrometheusRule and the tenant copy of the GPU monitoring dashboard (generated part). |
| `apps/05-health-checks.yaml` | App: the active health-check CronJobs, runner script and RBAC. |
| `apps/06-dashboards.yaml` | App: the fleet copy of the GPU monitoring dashboard for the control plane Grafana (generated). |
| `apps/07-gpu-driver-config.yaml` | App: the GPU Operator's kernel module parameter ConfigMap (`profilingForAllUsers`). |
| `dashboards/`, `render-dashboards.py` | The GPU monitoring dashboard source and the script that writes both copies. |
| `example/stackinstance-*.yaml` | StackInstances for each Stack. |
| `example/vcluster-template-gpu-private-nodes.yaml`, `example/nodeprofiles.yaml` | Not bundled. A provider-backed private GPU node pool template to copy and fill with your node provider. |
| `example/vcluster-template-gpu-manual-nodes.yaml` | Not bundled. A private-nodes GPU template for machines joined by hand or by a machine layer outside Platform. |
| `stack.json` | Repo-backed catalog entry: supported Platform versions and manifests to install. |
| `min-platform-version` | `5.1.0`. Keeps the Stack out of older Platform bundles. |
| `test-certified-manifests.sh` | Static checks, see Test changes. |

## Configure parameters

### fleet-observability-host

| Parameter | Default | Purpose |
| --- | --- | --- |
| `platformHost` | required | Platform URL with scheme, for example `https://platform.example.com`. Grafana signs in against it. |
| `platformNamespace` | `vcluster-platform` | Where Platform, the backend, the connector and Grafana live. |
| `connectorId` | `fleet-observability` | Connector name. The gateway Service is `gateway-<connectorId>`. |
| `serviceType` | `LoadBalancer` | `ClusterIP` only when every cluster is a shared-node cluster on this control plane cluster. |
| `serviceAnnotations` | empty | YAML key/value lines for the LoadBalancer Service. |
| `metricsBackendTLSSecret` | empty | Existing mTLS Secret shared by Prometheus and the gateway. Empty self-signs `metrics-backend-mtls`. |
| `prometheusStorageSize` | `20Gi` | Backend volume. |
| `grafanaAdminGroup` | empty | SSO group that gets the Grafana Admin role. Everyone else is a Viewer. |
| `grafanaCertSecret` | empty | Existing Grafana TLS Secret. Empty self-signs `grafana-server-tls`. |
| `fleetObservabilityDashboardUid` | `vcluster-fleet-observability` | Dashboard the Platform Fleet Observability page embeds. |
| `argoProject` | `default` | Argo CD project for every task. |
| `allowRemovalWithEnrolledClusters` | `false` | Off refuses to delete the Stack while clusters still report to its connector. On removes it anyway, see Remove. |

Published outputs: `connector`, `gatewayservice` (in-cluster name), `grafanaurl`. Platform serves them from the StackInstance's `outputs` subresource, not from `.status`:

```bash
kubectl get --raw /apis/management.loft.sh/v1/namespaces/p-default/stackinstances/fleet-observability/outputs
```

### fleet-observability-cluster and fleet-observability-gpu-cluster

| Parameter | Default | Purpose |
| --- | --- | --- |
| `argoProject` | `default` | Argo CD project for every task. |
| `collectorNamespace` | `observability` | Must match `integrations.observability.gatewaySecret.namespace` on the cluster. |
| `gatewaySecretName` | `metrics-writer` | Must match `integrations.observability.gatewaySecret.name`. |
| `collectionInterval` | `30s` | Scrape interval for the collector's own jobs. |
| `otlpCaData` | empty | Only for clusters without delivery. Overrides the delivered `ca.crt`. |

GPU variant only:

| Parameter | Default | Purpose |
| --- | --- | --- |
| `gpuNodeSelector` | empty | `key=value` selector for nodes that count toward `minGPUs`. |
| `cpuNodeSelector` | empty | `key=value` selector for the node that runs the gate Jobs. |
| `minGPUs` | `1` | Allocatable `nvidia.com/gpu` the scheduler must advertise before the exporters start. |
| `driverPreinstalled` | `false` | Skip the GPU Operator driver; the node image already carries it. |
| `profilingForAllUsers` | `false` | Load the operator-managed driver with `NVreg_RestrictProfilingToAdminUsers=0`, see GPU profiling. |
| `gpuOperatorVersion`, `fleetIntelligenceAgentVersion` | pinned | Chart versions. |
| `tenantMonitoring` | `true` | kube-prometheus-stack in `monitoring` with the GPU alert rules and the GPU monitoring dashboard. |
| `alertReceiver` | `webhook` | How Alertmanager delivers alerts: `webhook`, `slack` or `pagerduty`, see Tenant monitoring and alerting. |
| `alertWebhookUrl` | empty | Endpoint for the `webhook` and `slack` receivers. A credential. Empty, with no routing key, keeps alerts in Alertmanager and Grafana only. |
| `alertPagerDutyRoutingKey` | empty | PagerDuty Events API v2 routing key for the `pagerduty` receiver. A credential. |
| `grafanaAdminPassword` | empty | Tenant Grafana admin password. Empty lets the chart generate one, stored in the release's grafana Secret. |
| `healthChecks` | `true` | Weekly active health checks on idle GPU nodes. |
| `healthCheckSchedule` | `0 3 * * 0` | Cron schedule, Sunday 03:00 by default. |
| `diagLevel` | `3` | `dcgmi diag` level (1 to 4). |
| `ncclTests`, `gpuBurn`, `ibWriteBw`, `nvbandwidth` | `true`, `true`, `false`, `false` | Which checks run besides `dcgmi diag`. |
| `gpuBurnSeconds` | `300` | How long the weekly gpu-burn loads each node. |
| `cordonOnFailure` | `true` | Cordon and label a node that fails a check. Off records the result only. |
| `ncclMinBusBandwidth` | `0` | The nccl check fails below this average bus bandwidth in GB/s; 0 disables it. |
| `burnInGpuBurnSeconds`, `burnInTimeoutMinutes` | `7200`, `180` | gpu-burn duration and per-check timeout of the burn-in CronJob, see Burn-in. |

Published output of the GPU variant: `gpucount`.

### fleet-observability-tenant

The bundled template is the minimum: a shared-node cluster plus the three blocks below. It passes no Stack parameters, so every cluster created from it follows the Stack's defaults, now and after upgrades.

| Parameter | Default | Purpose |
| --- | --- | --- |
| `connector` | `fleet-observability` | The `connectorId` the host Stack created. |
| `platformNamespace` | `vcluster-platform` | Where the gateway runs, for the shared-node DNS mapping. |
| `argoConnector` | required | Argo CD connector for the new cluster. |
| `gpu` | `false` | Off installs `fleet-observability-cluster`. On installs `fleet-observability-gpu-cluster`, which owns the GPU Operator. |

To change a Stack value for a whole fleet (say `driverPreinstalled`), copy the template and set the value as a literal under `deploy.stacks[].parameters`, as the examples do. A value passed there is pinned on each cluster's StackInstance and stops following the Stack default, so pass only what differs. Do not re-declare Stack parameters as template parameters: the copies drift from the Stack's defaults, and the UI then shows two places to set one thing.

Editing the parameters in a template does not reach clusters already created from it: the VirtualClusterInstance reports `TemplateSynced=False` ("Instance is out of date"). Set `spec.templateRef.syncOnce: true` on it, or use Update on the cluster in the UI, and the StackInstance picks up the new values.

## Install

Platform installs these resources from the repo-backed catalog. Use them from **Management > Stacks & Apps** or through the management API. The files in this directory are the development sources.

### Control plane cluster, once

1. Confirm no other Secret is already the fleet default connector:

   ```bash
   vcluster platform connect management
   kubectl -n vcluster-platform get secret -l platform.vcluster.com/fleet-observability-connector=true
   ```

2. Enable Argo CD on the control plane cluster by setting the Argo CD connector on its `Cluster` object:

   ```bash
   kubectl patch clusters.management.loft.sh loft-cluster --type merge \
     -p '{"spec":{"argoCD":{"enabled":true,"connector":"<your Argo CD connector>"}}}'
   ```

   Without it, the host StackInstance stays `Pending` and its `backend` task reports `Blocked` with `cluster loft-cluster does not have spec.argoCD.connector set`. The StackInstance continues on its own once the connector is set.

3. Create a StackInstance from `fleet-observability-host` against `loft-cluster` in project `default`, setting `platformHost`. See `example/stackinstance-host.yaml`.
4. Wait for the StackInstance to report Healthy. Platform deploys the gateway from the connector Secret as soon as the `connector` task finishes:

   ```bash
   kubectl get stackinstance fleet-observability -n p-default \
     -o jsonpath='{.status.phase}{"\n"}{range .status.tasks[*]}{.name}{"\t"}{.phase}{"\t"}{.message}{"\n"}{end}'
   kubectl -n vcluster-platform get deploy,svc -l app.kubernetes.io/instance=fleet-observability
   ```

5. With `serviceType: LoadBalancer`, wait for the gateway Service to get an address. Credential delivery to private-node clusters fails until it does.

### Create a cluster that reports

Most operators already have cluster templates. Once the host Stack has created the fleet default connector, Platform adds the observability integration to every new cluster by itself, so a template needs two blocks in its `vcluster.yaml` values, and nothing per cluster:

```yaml
integrations:
  argoCD:
    enabled: true
    connector: <your Argo CD connector>

deploy:
  stacks:
    - name: observability
      templateRef:
        name: fleet-observability-gpu-cluster   # or fleet-observability-cluster without GPUs
      prunePolicy: Prune
```

Platform writes `integrations.observability` with `enabled: true` and the fleet default connector's name into the values of a new cluster that has no `integrations.observability` key. It decides once, when the cluster is created:

- Clusters that existed before the connector, or before the Platform upgrade that brought this behavior, are not changed. Add the block to them yourself, see Add observability to existing clusters.
- To keep a new cluster out, set `integrations.observability.enabled: false` in its values.
- A cluster that names a connector keeps that connector.

Write the block yourself, as a third one, for existing clusters and to name a connector explicitly:

```yaml
integrations:
  observability:
    enabled: true
    connector: fleet-observability      # the host Stack's connectorId
```

Shared-node clusters with a `ClusterIP` connector also need the DNS mapping from `virtualclustertemplate.yaml` (`controlPlane.coredns` embedded and `networking.resolveDNS` for the gateway Service); Platform does not add it. Label the template's `instanceTemplate` with `loft.sh/stacks-sync: "true"` so template syncs carry changes to the entry.

With no template of your own, create the cluster from the bundled `fleet-observability-tenant` template, setting `argoConnector` and `gpu`. It sets the observability block explicitly, so it also works for a connector that is not the fleet default. Either way Platform generates a StackInstance that installs the matching Stack. Its name combines the cluster name, the `deploy.stacks` entry name and a generated suffix, for example `my-cluster-observability-f84ce1`, so find it by label:

```bash
kubectl get stackinstances -n p-<project> -l loft.sh/vcluster-instance-name=<cluster>
```

With the GPU Stack, the Stack installs the GPU Operator itself and waits for a GPU to become schedulable before adding the Fleet Intelligence Agent (observed: Healthy about two minutes after a node with two GPUs joined a private-nodes cluster).

For a fleet, make the template that carries the two blocks the project's default (`allowedTemplates[].isDefault`). Provisioning scripts for private nodes must join the node and nothing more: the Stack owns the GPU Operator, and a script that installs it as well fails on a CRD conflict.

When you create the cluster through the management API rather than the UI, pass every template parameter; a missing `connector` fails validation with "connector is required when observability is enabled":

```yaml
apiVersion: management.loft.sh/v1
kind: VirtualClusterInstance
metadata:
  name: my-cluster
  namespace: p-<project>
spec:
  owner:
    user: admin
  clusterRef:
    cluster: loft-cluster
  templateRef:
    name: fleet-observability-tenant
  parameters: |
    connector: fleet-observability
    platformNamespace: vcluster-platform
    argoConnector: <your Argo CD connector>
    gpu: "false"
```

Until the host Stack has created the connector, the cluster reports the condition `ObservabilityConnectorUnresolved` with reason `ObservabilityConnectorUnusable`, and the collector pods wait on the `metrics-writer` Secret. Both clear on their own once the connector exists.

### Add observability to existing clusters

Clusters created from a template follow that template, and the Platform UI edits the template, not the cluster. Platform adds the observability integration only to new clusters, so existing ones need it written out. The fleet-wide path is: add all three blocks from the previous section (`integrations.observability`, `integrations.argoCD` and `deploy.stacks`) to your template, then sync it to its clusters. Every synced cluster receives credentials and its own StackInstance, and clusters created later get them at creation.

For a single cluster with inline values (no template), add the same blocks to its `vcluster.yaml` and apply; Platform creates the StackInstance from the `deploy.stacks` entry. Confirm the delivered Secret inside the cluster:

```bash
kubectl -n observability get secret metrics-writer -o jsonpath='{.metadata.labels}'
```

A StackInstance can also be created by hand from `example/stackinstance-cluster.yaml` or `example/stackinstance-gpu-cluster.yaml`; the `integrations` blocks are still required. A cluster that already runs a hand-installed GPU Operator takes `fleet-observability-cluster`, not the GPU Stack, which would install a second operator.

### GPU clusters on private nodes

Two examples, both needing `serviceType: LoadBalancer` on the host Stack because private nodes cannot reach the gateway's in-cluster Service name:

- `example/vcluster-template-gpu-private-nodes.yaml` with `example/nodeprofiles.yaml`: a provider-backed pool. Set the node provider and node types for your fleet.
- `example/vcluster-template-gpu-manual-nodes.yaml`: no provider; join the GPU machines yourself after creation. The Stack's gate waits for the GPUs.

### Single node pool

If the node provider offers only GPU node types, run everything on the GPU pool: omit `cpuNodeSelector`, leave the GPU NodeProfile untainted, and set `driverPreinstalled` to `"true"` when the provider installs the NVIDIA driver on the host (the GPU Operator uses a host driver it finds loaded, so moving to its driver container later means removing the host driver first, see GPU profiling). Tested with one `g2-standard-4` L4 spot node: node joined in 4 minutes, every task Healthy about 25 minutes after cluster creation.

## Verify

1. The StackInstance and every task report Healthy (command above).
2. The gateway received writes:

   ```bash
   kubectl -n vcluster-platform port-forward svc/gateway-fleet-observability 8081:8081 &
   ```

   Create a `metrics-reader` access key scoped to the cluster, then query `up` with the project and instance headers as described in the Platform docs under Query fleet metrics. A non-empty result confirms the path.

3. Open `https://<platform-host>/grafana/`. The Fleet Observability dashboard lists the cluster, and the cluster's Observability tab in the Platform UI shows the Cluster Metrics dashboard.
4. GPU variant: the GPU Overview dashboard shows the GPUs, and these series exist for the cluster: `DCGM_FI_DEV_GPU_UTIL`, `DCGM_FI_PROF_SM_ACTIVE`, `DCGM_FI_DEV_ECC_DBE_VOL_TOTAL`.
5. GPU variant, tenant monitoring: `kubectl -n monitoring get pods` shows Prometheus, Alertmanager, Grafana, node-exporter and kube-state-metrics, `kubectl -n gpu-operator get servicemonitor` shows the dcgm-exporter ServiceMonitor, and the Prometheus rules API lists the `fleet-observability-gpu` group.
6. GPU variant, health checks: run one now and watch the node label appear:

   ```bash
   kubectl -n monitoring create job --from=cronjob/gpu-healthcheck-weekly run-now
   kubectl -n monitoring logs -f job/run-now
   kubectl get nodes -L fleet-observability.vcluster.com/healthcheck-dcgm-diag
   ```

## Tenant monitoring and alerting

With `tenantMonitoring` on (the default), the GPU Stack installs kube-prometheus-stack into the cluster's `monitoring` namespace: Prometheus, Alertmanager, Grafana, node-exporter and kube-state-metrics, all visible with `helm list -n monitoring` and `kubectl get pods -n monitoring`. Prometheus selects every ServiceMonitor, PodMonitor and PrometheusRule in the cluster, so it scrapes dcgm-exporter (the GPU Operator's ServiceMonitor) and loads the Stack's GPU rules. The chart's scheduler, controller manager, etcd and kube-proxy targets are off, with their default alerts: the first three run in the vCluster control plane, outside the cluster, and kube-proxy serves metrics on localhost only, so their targets would always be down and alerts such as `KubeSchedulerDown` would always fire.

The rules (`apps/04-gpu-rules.yaml`, group `fleet-observability-gpu`): XID errors and GPU fell off the bus (XID 79), ECC double-bit and single-bit volatile errors, PCIe replays, GPU and memory temperature, row-remap failure, exporter down, required DCGM fields missing, failed active health checks, GPU node NotReady or cordoned, and a labeled heuristic for stalled jobs. `GpuDcgmMetricMissing` checks each GPU for the fields used by these rules, including both ECC volatile totals. It warns after ten minutes only while dcgm-exporter is up and another GPU metric is present. No GPU means no alert; an exporter restart pauses the timer. It excludes `DCGM_FI_DEV_XID_ERRORS`, which has no samples on a healthy GPU without an XID event, and does not detect a GPU for which all DCGM fields disappear at once. Thresholds for the two temperature rules are App parameters. The group also records `gpu:tflops`, the estimated TFLOP/s per GPU (by `Hostname`, `gpu` and `modelName`): the tensor pipe's activity times the model's peak, the same expression the GPU Monitoring dashboard's TFLOP/s panel used and now reads. `render-dashboards.py` writes it. The fleet dashboard keeps the inline expression, because the fleet Prometheus does not load these rules.

Alertmanager sends every alert to one receiver, chosen by `alertReceiver`:

| `alertReceiver` | Set | Alertmanager config |
| --- | --- | --- |
| `webhook` (default) | `alertWebhookUrl` | `webhook_configs`. Posts Alertmanager's own JSON payload, so the endpoint must accept it: an Alertmanager webhook adapter or a service's Alertmanager integration (Opsgenie has one). A Slack incoming webhook or the PagerDuty Events API rejects or garbles this payload; use the receivers below for those. |
| `slack` | `alertWebhookUrl`, a Slack incoming webhook URL | `slack_configs` with `api_url`. Posts to the webhook's channel. |
| `pagerduty` | `alertPagerDutyRoutingKey` | `pagerduty_configs` with `routing_key` (Events API v2). |

Every receiver sends resolved notifications. With nothing set for the chosen receiver, alerts go to the `null` receiver and stay visible in Alertmanager and Grafana only. The URL and the routing key are credentials: both are password parameters, and neither belongs in a StackInstance kept in Git. For routing beyond one receiver, edit the Alertmanager config of the release or replace this App.

Signed-in users of the tenant Grafana are Editors, so a tenant can add dashboards and alert rules. Reach it with:

```bash
kubectl -n monitoring port-forward svc/$(kubectl -n monitoring get svc -l app.kubernetes.io/name=grafana -o jsonpath='{.items[0].metadata.name}') 3000:80
```

and sign in as `admin` with `grafanaAdminPassword`, or, when that was left empty, the generated one:

```bash
kubectl -n monitoring get secret -l app.kubernetes.io/name=grafana -o jsonpath='{.items[0].data.admin-password}' | base64 -d
```

The GPU monitoring dashboard is provisioned there and, as a fleet-wide copy, in the control plane Grafana.

Who can open the tenant Grafana: it has no SSO, anonymous access or self sign-up (chart defaults), and its Service is `ClusterIP`, so it is reachable only through a port-forward or an ingress you add. Out of the box one account exists, `admin`, and whoever can read the grafana Secret in `monitoring` (or knows `grafanaAdminPassword`) can sign in as it. To give other people access, sign in as `admin` and create their users under Administration, Users and access, Users; new users join the main organization as Editors (`auto_assign_org_role`), and an admin can change a user's role there. People also need Kubernetes access that allows `port-forward` to the Grafana Service in `monitoring`, unless you expose it.

### Next to the Run:ai Stack

Dedicated pairing: one GPU Operator in `gpu-operator` and one kube-prometheus-stack in `monitoring`, both owned by this GPU Stack. Set `tenantMonitoring: "true"` here and one parameter on Run:ai:

```yaml
parameters:
  gpuProvider: existing
```

Run:ai's GPU task waits for `clusterpolicy/cluster-policy` to become ready and the `nvidia-dcgm-exporter` Service to exist. Its Prometheus task waits for `deployment/kube-prometheus-stack-operator`. Both install no chart. The Run:ai namespace task leaves an existing Fleet-owned `gpu-operator` Namespace untouched. Fleet may be installed first without namespace cleanup; missing dependencies fail with a fix rather than creating duplicate operators. This parameter still needs explicit selection: chart Apps cannot be conditional and StackTemplate templateRefs render without cluster `lookup`, so `standard` cannot auto-detect Fleet.

Central pairing differs: the Run:ai host Stack installs GPU Operator on the control plane cluster, Fleet's host Stack installs none, and tenant clusters take `fleet-observability-cluster` (collector only), never the GPU Stack. Installing the GPU Stack there starts a second operator against the same GPUs and collides with the Run:ai tenant shim Service.

With `gpuProvider: standard` and `installPrometheusOperator` left on, both Stacks try to install the chart under the same names, and Helm refuses whichever comes second. The failing task (`monitoring` here, `prometheus` in the Run:ai Stack) reports an error of this form:

```
Unable to continue with install: ClusterRole "kube-prometheus-stack-operator" in namespace "" exists and cannot be imported into the current release: invalid ownership metadata; annotation validation error: key "meta.helm.sh/release-name" must equal "<this release>": current value is "<the other release>"
```

The resource it names can differ; the cause is the same. Use the dedicated pairing above, or let Run:ai own both operators without the Fleet GPU Stack.

Not tested on a cluster: the Run:ai Stack pins chart 87.17.0 for its own operator and this Stack installs 92.17.0, so Run:ai runs against a newer Prometheus operator and newer CRDs than it ships with.

Fleet-level alerting (rules on the control plane Grafana over every cluster) is not part of this Stack: the Platform query proxy that Grafana reads through authenticates the signed-in user, so server-side rule evaluation has no identity. See Engineering handover.

## Active health checks

With `healthChecks` on (the default), the GPU Stack installs the CronJob `gpu-healthcheck-weekly` in `monitoring` on `healthCheckSchedule` (Sunday 03:00 by default). Each run is a dispatcher Job (Platform image) that runs the enabled checks one after another: it lists the GPU nodes, skips nodes that are cordoned or have GPU pods running, waits for any other health-check Job on a node to finish, and creates one Job per idle node, pinned to it and requesting its whole GPU capacity:

| Check | Default | Image | What passes |
| --- | --- | --- | --- |
| `dcgm-diag` | on | `nvcr.io/nvidia/cloud-native/dcgm` (NVIDIA) | `dcgmi diag -r <diagLevel>` exit 0, run against the image's own host engine, privileged like the operator's DCGM DaemonSet. |
| `nccl` | on | `ghcr.io/coreweave/nccl-tests` (CUDA 12.2 build, runs on driver 535 and newer) | `all_reduce_perf` over every GPU on the node, data-checked, exits 0; with `ncclMinBusBandwidth` set, also meets that bus bandwidth. |
| `gpu-burn` | on | `docker.io/oguzpastirmaci/gpu-burn` (community) | `gpuBurnSeconds` (300 by default) of full load with tensor cores and no `FAULTY` in the output. Cost: each idle GPU node runs at full GPU load for that long every week. |
| `nvbandwidth` | off | `ghcr.io/slapshin/nvbw` (community build of NVIDIA/nvbandwidth on CUDA 12.8, runs on driver 570 and newer) | `nvbandwidth -t host_to_device_memcpy_ce device_to_host_memcpy_ce` exits 0 with a `SUM` bandwidth line for both directions and no `ERROR` line (nvbandwidth exits 0 even when a testcase is waived or fails). A single-node PCIe check; set `nvbandwidthImage` to run your own build. |
| `ib-write-bw` | off | perftest in the nccl-tests image | Loopback `ib_write_bw` on the node's first RDMA device (InfiniBand or RoCE), privileged so it can open `/dev/infiniband`. A smoke test, not a pairwise two-node test. A node without an RDMA device fails it (and is cordoned with `cordonOnFailure`), so turn it on only where every GPU node has one. |

Each check on each node gets `jobTimeoutMinutes` (45 by default, a fixed value in the Stack), which covers `dcgmi diag` level 3, nccl-tests and a 300-second gpu-burn on an 8-GPU node; level 4 takes up to two hours, so use it through the burn-in CronJob, not the weekly one. Nodes are tested one after another, so a run lasts roughly the per-node time multiplied by the number of idle GPU nodes. The dispatcher Job carries only a 6-day backstop deadline.

Results surface three ways: a node label `fleet-observability.vcluster.com/healthcheck-<check>` (`pass`, `fail`, `skipped-busy`, `skipped-cordoned`) with a timestamp annotation, a ConfigMap `gpu-healthcheck-<check>-<node>` in `monitoring` with the last 40 lines of output, and the Jobs themselves, which kube-state-metrics exports to the tenant Prometheus (`kube_job_status_failed`, alert `GpuHealthCheckFailed`) and the collector exports to the fleet (`k8s_job_failed_pods`, the GPU monitoring dashboard's health-check tables). With `cordonOnFailure` on (the default), a failed node is also cordoned and labeled `k8saas.nvidia.com/cordon-by=fleet-observability-healthcheck` with the check as `cordon-reason`, the keys NVIDIA's node tooling uses, so operators can tell this cordon from others; uncordon it after repair. Run everything now with `kubectl -n monitoring create job --from=cronjob/gpu-healthcheck-weekly run-now`, or one check with `--from=cronjob/gpu-healthcheck-<check>` (those five CronJobs are suspended templates).

## Burn-in

The suspended CronJob `gpu-healthcheck-burn-in` runs the same dispatcher with acceptance settings for nodes before they take work:

| Check | Burn-in setting |
| --- | --- |
| `dcgm-diag` | `dcgmi diag -r 4`, the extended diagnostics (up to two hours per node). |
| `nccl` | `all_reduce_perf` over every GPU, data-checked, held to `ncclMinBusBandwidth`. |
| `gpu-burn` | `burnInGpuBurnSeconds` of full load (two hours by default). |
| `nvbandwidth`, `ib-write-bw` | Included when their switches are on. |

Each check on each node gets `burnInTimeoutMinutes` (180 by default); raise it with `burnInGpuBurnSeconds`. Expect about four to five hours per 8-GPU node with the defaults, nodes one after another.

To burn in new nodes:

1. Set `ncclMinBusBandwidth` from a known-good node of the same type: run the weekly checks there and read the `Avg bus bandwidth` line from the `gpu-healthcheck-nccl-<node>` ConfigMap. With `0` the nccl check proves only that collectives complete. Turn on `nvbandwidth` when the driver is 570 or newer, and `ibWriteBw` when the nodes have RDMA NICs.
2. Keep regular workloads off the new nodes with a taint, for example `kubectl taint node <node> fleet-observability.vcluster.com/burn-in=:NoSchedule`. The check Jobs tolerate every taint and are pinned by node name. Do not cordon them: the dispatcher skips cordoned nodes.
3. Start the run: `kubectl -n monitoring create job --from=cronjob/gpu-healthcheck-burn-in burn-in`, and follow it with `kubectl -n monitoring logs -f job/burn-in`. It tests every idle, uncordoned GPU node, not only the new ones.
4. Read the result: `kubectl get nodes -L fleet-observability.vcluster.com/healthcheck-dcgm-diag,fleet-observability.vcluster.com/healthcheck-nccl,fleet-observability.vcluster.com/healthcheck-gpu-burn`, and the `gpu-healthcheck-<check>-<node>` ConfigMaps in `monitoring` for the last lines of each check's output.

A node passes burn-in when every check it ran is labeled `pass` with a timestamp annotation from this run and the `burn-in` Job completed. `fail` on any check fails the node (with `cordonOnFailure` it is also cordoned and labeled with the check as `cordon-reason`); `skipped-busy` or `skipped-cordoned` means the node was not tested. Remove the taint from nodes that passed.

## GPU profiling

NVIDIA restricts GPU performance counters to administrators by default (`NVreg_RestrictProfilingToAdminUsers=1`, since CVE-2018-6260), so `ncu` and other profilers fail for other users. With `profilingForAllUsers` on and the driver managed by the GPU Operator, the `driverconfig` task writes `NVreg_RestrictProfilingToAdminUsers=0` to the ConfigMap `fleet-observability-kernel-module-params` in `gpu-operator`, and the operator loads the driver with it (`driver.kernelModuleConfig`). Check it with `kubectl -n gpu-operator get cm fleet-observability-kernel-module-params -o yaml`, or on a node with `cat /proc/driver/nvidia/params | grep RestrictProfiling`.

Turning it on exposes the counters to every user on the node, which is the side channel the CVE describes; keep it off where tenants do not trust each other. Changing it reloads the driver, so GPU workloads on each node restart.

With `driverPreinstalled` on, the driver comes from the host image and the operator never loads it, so this switch does nothing and the API cannot show the setting. Either set `options nvidia NVreg_RestrictProfilingToAdminUsers=0` in the host's `/etc/modprobe.d/` (or the image build) and check it on the node, or move the node to the operator's driver. Tested on one H100 node with Ubuntu 22.04 and kernel 6.8:

1. On the node, purge the host driver packages (`nvidia-driver-*`, `nvidia-dkms-*`, the driver branch's `libnvidia-*`, `nvidia-fabricmanager-*`, `nvidia-persistenced`, `nvidia-modprobe`); the container toolkit can stay. Blacklist nouveau, run `update-initramfs -u` and reboot. `lsmod | grep nvidia` is then empty.
2. Remove `driverPreinstalled` from the cluster's template (or set it to `"false"`), set `profilingForAllUsers` to `"true"`, and sync the cluster to the template (see Configure parameters).
3. Wait for `kubectl get clusterpolicy` to report `ready`, then check `RmProfilingAdminOnly: 0` in `/proc/driver/nvidia/params` on the node.

The Stack pins the operator-managed driver to 595.91.07; a preinstalled driver still comes from the node image. Changing that pin reloads the driver, so GPU workloads restart. Do not cordon the node of a single-node cluster for this: kube-prometheus-stack's admission hook Job cannot schedule, the `monitoring` task fails, and the GPU Operator task waits behind it. GPU workloads cannot land early anyway, because the node advertises no GPUs until the driver is up.

## Upgrade

When Platform syncs a new catalog release, it replaces the catalog-managed resources. A StackInstance resolves its StackTemplate on every reconciliation, so changed defaults reach existing StackInstances that do not set that parameter themselves. Templates and StackInstances that pass the parameter keep their values. This is the opposite of a hand-made Argo CD application, which keeps the parameter values it was created with. Chart versions are parameters with pinned defaults; set them on the StackInstance to move a cluster ahead of the catalog.

Upgrading from a release of this Stack that did not pin the kube-prometheus-stack names renames the tenant monitoring resources: the operator, Prometheus and Alertmanager move from release-derived names to `kube-prometheus-stack-*`, and their pods are replaced. The tenant Prometheus has no persistent volume, so its history (10 days at most) starts over. Fleet metrics on the control plane cluster are not affected. Grafana, node-exporter and kube-state-metrics keep their names.

Customized copies of the templates do not receive catalog updates. To customize, copy the StackTemplate under a new name and remove the `vcluster.com/certified` annotation.

## Remove

Clusters: when paired with a dedicated Run:ai Stack, remove Run:ai first; removing Fleet first takes away its GPU and Prometheus operators. Then delete the Fleet StackInstance, or delete the cluster. The collector and the GPU Applications are pruned. The `gpu-operator` and `fleet-intelligence` namespaces remain.

Control plane cluster: delete the clusters' StackInstances and take the clusters off the connector first, then delete the host StackInstance.

Removal is refused while clusters remain enrolled. Before the connector is removed, a check Job lists every cluster whose `vcluster.yaml` enables `integrations.observability` with this connector, and fails when it finds one. The StackInstance then stays in phase `Deleting`. Its task list does not show the failure (observed: every task still reads Healthy); the Job log names the clusters, and the Platform log repeats `Job/vcluster-platform/fleet-observability-connector-removal-check not ready. status: Failed` on each retry:

```bash
kubectl -n vcluster-platform logs job/fleet-observability-connector-removal-check
```

Delete those clusters or set `integrations.observability.enabled: false` on them, and Platform's next uninstall attempt passes (it retries within a minute or two).

To remove the Stack with clusters still enrolled, set `allowRemovalWithEnrolledClusters` to `"true"` on the StackInstance, wait for it to reconcile, then delete it; those clusters stop reporting. Set it before you delete: the check runs from the release as it was last deployed, so a value changed on a StackInstance that is already in deletion never reaches it (observed).

For a deletion that is already held by the check, use the annotation it reads on every attempt. On the control plane cluster:

```bash
kubectl -n vcluster-platform annotate configmap fleet-observability-connector-info \
  fleet-observability.vcluster.com/allow-removal=true
```

Platform's next retry (within a minute or two) then removes the connector with the clusters still enrolled, and they stop reporting. The ConfigMap is `<connectorId>-connector-info` in the namespace the `connector` App deployed to; it is removed with the Stack, so the annotation does not carry over to a reinstall. Whoever may annotate that ConfigMap can lift the protection, so keep write access to the Platform namespace with administrators.

Limits of the check:

- It holds the deletion for one hour, unless the annotation above is set first. Platform retries the uninstall that long, then gives up, reports the `connector` release as orphaned and goes on to remove the backend. The connector Secret and the gateway then remain without a backend behind them. The failed removal check also leaves a Job and ServiceAccount in the Platform namespace. It leaves a Role and RoleBinding in the connector App's release namespace, plus a cluster-wide ClusterRole and ClusterRoleBinding. After Platform gives up, remove them:

  ```bash
  kubectl -n vcluster-platform delete job,serviceaccount fleet-observability-connector-removal-check
  kubectl -n vcluster-platform delete role,rolebinding fleet-observability-connector-removal-check
  kubectl delete clusterrole,clusterrolebinding fleet-observability-connector-removal-check
  ```

  In the first command, replace `vcluster-platform` with `platformNamespace` if changed. In the second, use the namespace the connector App is installed in (`defaultNamespace: vcluster-platform` unless changed). In all three, replace `fleet-observability` with `connectorId` if changed.

  Real deletion protection is tracked in ENGAPPS-1291.
- It guards the `connector` task. Platform removes a Stack's tasks in reverse dependency order, so Grafana and the dashboards are removed before the check runs, and the backend only after the connector is gone. While the check holds, clusters keep writing metrics but the fleet Grafana is down, and a StackInstance in deletion cannot be brought back. Take the clusters off the connector before deleting.
- It reads the values Platform last rendered for each cluster. A cluster that is itself being deleted counts until it is gone.

What removal leaves:

- The connector Secret is removed with the `connector` App, and Platform removes the gateway, its LoadBalancer and the Grafana datasources within about 30 seconds. Argo CD prunes Prometheus and Grafana.
- **Historical metrics are kept when the bundled Prometheus template includes ENGAPPS-1292.** It marks its volume so Argo CD does not delete it: the PVC `prom-prometheus-server` in the Platform namespace survives, and a reinstall of the host Stack uses it again (observed with that template: same volume, earlier data blocks present). A reinstall issues a new gateway certificate, so restart the collectors afterwards, see Known limitations. `prunePolicy` on the StackInstance does not do this: it only decides what happens to a task that is dropped from the Stack while the StackInstance lives.
- Purging the metrics is a separate, deliberate step: an admin deletes the PVC after the Stack is gone (`kubectl -n vcluster-platform delete pvc prom-prometheus-server`). The retention period and who approves a purge are not defined yet, see Engineering handover.
- The `grafana-cert-bootstrap` and `metrics-backend-cert-bootstrap` AppInstances the bundled templates create in `p-default` (delete them to remove the self-signed Secrets), and the install check hook's ServiceAccount, Role, RoleBinding and finished Job in the Platform namespace, which the next install replaces. The removal check deletes its own ServiceAccount, Role, RoleBinding, ClusterRole, ClusterRoleBinding and Job once it passes.

## Engineering handover

Open questions for the Platform and vCluster teams, found while building and testing this Stack. Each is something the Stack works around today.

- **Fleet-level alerting.** The query proxy authenticates the signed-in user's cookie, so the control plane Grafana cannot evaluate alert rules server-side. A service identity for the proxy, or alert evaluation in the gateway, would allow fleet-wide rules; until then alerting is per cluster.
- **Bundled `fleet-observability-prometheus` and `fleet-observability-grafana`.** Rule files and Alertmanager on the backend, and `sidecar.alerts` plus an Editor group on Grafana, so fleet dashboards and rules can be provisioned from ConfigMaps and operators can edit.
- **`platformHost`.** The certified-stack loader could fill it from `LOFT_HOST` as the bundled Grafana template does, and the Fleet Observability page could offer an Install action that creates the host StackInstance.
- **Argo CD registration of the control plane cluster** goes through the Platform proxy URL; on a loft.host tunnel that takes the tunnel down. An in-cluster registration option would remove the only operational hazard the host Stack has.
- **Collector behavior.** kubelet and cAdvisor scrapes fail on shared-node clusters, and collectors keep a stale gateway endpoint and CA after a Secret refresh until restarted. A shared-node collector also cannot reach a `ClusterIP` connector without the template's DNS mapping; the delivered endpoint could instead be an address the cluster can resolve.
- **Retention and purge of fleet metrics.** Historical metrics survive removal of the host Stack until someone deletes the volume. Product and security still have to define the retention period and who approves a purge; until then a purge is an admin deleting the PVC, see Remove.
- **Removal protection.** The host Stack's removal check is a Helm hook, which Platform stops waiting for after an hour. ENGAPPS-1291 replaces it with deletion protection in Platform.
- **Health checks that need more than a Stack.** Pairwise `ib_write_bw` across nodes, TinyMeg2 and Megatron convergence, dmesg and syslog shipping (Promtail), and a results exporter instead of Job status.

## Known limitations

- **Platform 5.1.0 or later only.** The catalog entry and `min-platform-version` both exclude older releases.
- **The control plane cluster's own metrics are not collected.** Credential delivery exists only for clusters with a vCluster control plane, and an Argo CD task cannot be made optional. To collect the control plane cluster, create a `metrics-writer` access key with `spec.scope.clusters`, store it as the `metrics-writer` Secret in `observability` with keys `endpoint`, `token` and `ca.crt`, and deploy the bundled `cluster-collector` template to the control plane cluster.
- **The host Stack needs a Platform with a real ingress host.** Its tasks are Argo CD Applications targeting the control plane cluster, so Platform registers that cluster in Argo CD through the Platform proxy URL, and Argo CD's controller caches the whole control plane cluster through it. On a Platform reached through a loft.host tunnel that traffic takes the tunnel down within minutes. Use the host Stack only where the Platform URL is served by an ingress on the control plane cluster.
- **Fixed destination for the host Stack.** The bundled Prometheus and Grafana templates create AppInstances in `p-default` for `loft-cluster`. Other control plane clusters or projects are not supported by this Stack.
- **One fleet default connector.** The `connector` task refuses when another Secret carries `platform.vcluster.com/fleet-observability-connector: "true"`. Remove it or install with its `connectorId`.
- **Shared-node clusters on other control plane clusters** cannot use a `ClusterIP` connector; use `LoadBalancer`.
- **Metrics only at the fleet level.** Logs (`collectLogs` on the collector) are not part of this version. Alerting exists per cluster (Tenant monitoring and alerting); the fleet backend's Alertmanager stays disabled and fleet Grafana users other than the admin group are Viewers.
- **Collectors read the delivered endpoint and CA once, at start.** Platform refreshes the `metrics-writer` Secret when the gateway's address or certificate changes, for example after the host Stack is reinstalled, but a running collector keeps the old values (the token is re-read on every request). Restart the collectors in every cluster after such a change, once the refreshed Secret has arrived (observed: about four minutes after a reinstall; a restart before that picks up the old CA again): `kubectl -n observability rollout restart daemonset/otel-daemon-agent deployment/otel-deploy`. The symptom is `Exporting failed` in the collector log while the gateway shows no denied requests.
- **Delivery to a cluster created before the host Stack takes up to ten minutes.** The cluster's delivery loop backs off to its ten-minute interval after Platform refuses a connector that does not exist yet. The collector StackInstance can report Degraded on its task deadline meanwhile; it returns to Healthy on its own once the Secret arrives and the collector pods start (observed: Secret delivered about five minutes after the gateway came up, StackInstance Healthy about seven minutes later).
- **kubelet and cAdvisor scrapes fail on shared-node clusters.** The bundled collector's per-node jobs target the node by name on port 10250, and a shared-node cluster cannot resolve the control plane cluster's node names. Node-level CPU, memory and filesystem still arrive through the collector's host metrics preset. The `vcluster-etcd` job also logs scrape failures on clusters that do not use etcd as the backing store; the `vcluster-kine` job covers them. Both are bundled-template behaviors, not Stack parameters.
- **Tenant monitoring is per cluster and sized small.** Prometheus requests 100m CPU and 512Mi, Grafana 50m and 128Mi, retention 10 days. Next to the Run:ai Stack only one of the two may install kube-prometheus-stack, see Next to the Run:ai Stack.
- **Run:ai integration requires an explicit parameter and cluster verification.** Use the dedicated pairing under Next to the Run:ai Stack. Run:ai 2.26 against GPU Operator v26.3.3 and kube-prometheus-stack 92.17.0, including GPU views with the custom DCGM fields, still needs a cluster check.
- **The health-check images are pinned, three of them community-maintained.** `dcgmi diag` uses NVIDIA's DCGM image; nccl-tests and perftest come from CoreWeave's public image; gpu-burn from oguzpastirmaci/gpu-burn; nvbandwidth from slapshin/nvbw, a build of NVIDIA/nvbandwidth, because NVIDIA publishes no nvbandwidth image. All are App parameters for operators with their own registry.
- **No automatic cordon on passive GPU faults.** The Stack alerts on XID, ECC, PCIe and thermal signals and cordons only nodes that fail an active check. This Stack does not install NVSentinel, which cordons a node on a detected fault. Install the [NVSentinel Stack](../nvsentinel/README.md) on the GPU cluster for that.
- **DCGM volatile single-bit ECC can disappear while the exporter is healthy.** On one H100 PCIe node with the operator-managed 580.126.20 driver, DCGM 4.5.2 and dcgm-exporter 4.5.3-4.8.2, `DCGM_FI_DEV_ECC_SBE_VOL_TOTAL` vanished after two 15-second samples following a DCGM restart, while double-bit ECC stayed present. The same images with the host-preinstalled 595.91.07 driver reported it continuously. An extra `dcgmi dmon -e 310 -c 3` watch temporarily restored the series until the next DCGM restart; it is not a fix. The Stack now pins the operator-managed driver to 595.91.07 as a test candidate, but this has not yet been verified with an operator-managed driver and a fresh DCGM restart. The trigger within DCGM and the effect of driver source versus version remain unverified. `GpuDcgmMetricMissing` makes the drop visible but cannot restore the ECC alert while this field is absent.
- **dcgm-exporter does not reload its field list.** Changing the DCGM field list on a running cluster updates the ConfigMap but the exporter keeps the old set until its DaemonSet is restarted: `kubectl -n gpu-operator rollout restart daemonset/nvidia-dcgm-exporter`. New installs are unaffected.
- **dcgm-exporter and gpud report the same GPUs** under different metric families. Use one family per query.

## Test changes

```bash
./certified-stacks/fleet-observability/test-certified-manifests.sh
```

Needs Python 3 with PyYAML and Helm; with `jq` installed it also runs the removal check's Job script against fixtures. The script checks parameter wiring across the StackTemplates, Apps, tenant templates and examples, the task graph, timeouts, that every bundled template is called only with parameters it declares, and renders both Apps through `helm template` with the values the Stacks pass. CI runs this script; the catalog CI job validates `stack.json`. The workflow's default server-side dry run uses Platform 4.12 and does not validate this Stack against Platform 5.1.

CI has no loft-enterprise checkout, so one check runs only locally: that the bundled `nvidia-gpu-operator` template declares every parameter the `gpuoperator` task passes and that its default DCGM field list carries the fields this Stack needs. Run it when either side changes:

```bash
LOFT_ENTERPRISE_PATH=<loft-enterprise checkout> ./certified-stacks/fleet-observability/test-certified-manifests.sh
```

Before proposing changes, test on a non-production Platform 5.1.0 or later: install, create a cluster from the tenant template, query metrics through the gateway, update a parameter, and delete the cluster.
