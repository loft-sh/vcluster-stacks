# Stealthium GPU security agent Community Stack

<img src="icon.svg" alt="Stealthium" width="72" align="right" />

This Stack installs the [Stealthium](https://stealthium.io) agent, a security and
observability agent for GPU and AI infrastructure, in a tenant cluster or a connected cluster.

The agent runs once per node, below the container boundary. It instruments the NVIDIA driver and
the CUDA runtime on the node, so one agent on a GPU node observes every tenant scheduled on it,
with no per-tenant install. A GPU node that joins the cluster after the Stack is installed is
covered on its own.

The Stack has two tasks: one creates the credentials the chart reads, the other installs the
agent's Helm chart and waits for the DaemonSet. The Platform owns the Helm release. Deleting the
StackInstance removes the agent, the release and the credentials.

> [!IMPORTANT]
> This Stack is not marked `vcluster.com/certified`, and vCluster Platform does not bundle it.

## Contents

- [Architecture](#architecture)
- [Requirements](#requirements)
- [Files](#files)
- [Configure parameters](#configure-parameters)
- [Install](#install)
- [Verify](#verify)
- [Upgrade](#upgrade)
- [Remove](#remove)
- [Troubleshooting](#troubleshooting)
- [Test changes](#test-changes)
- [Support](#support)

## Architecture

| Task | Type | Template | Depends on | Timeout | Function |
| --- | --- | --- | --- | --- | --- |
| `secrets` | `app` | `stealthium-agent-secrets` | | `6m0s` | Creates the `stealthium-registry` pull Secret and the `stealthium-api-key` Secret in the `stealthium` namespace of the destination. |
| `agent` | `app` | `stealthium-agent-daemonset` | `secrets` | `12m0s` | Installs the `stealthium-agent` chart from `oci://registry.backend.stealthium.io/stealthium/release` into the `stealthium` namespace and waits for the DaemonSet. |

The chart creates one DaemonSet, a ServiceAccount, and the ClusterRole and ClusterRoleBinding
the agent uses to attribute GPU activity to pods and namespaces. Each agent pod derives a host
identity from the node's GPUs, registers with Stealthium, and streams its findings there.

Where the agent goes depends on which cluster owns the GPU nodes:

| Tenant cluster model | Who owns the GPU nodes | Destination |
| --- | --- | --- |
| Private nodes | The tenant cluster | `destination.virtualCluster`, one StackInstance per tenant cluster |
| Shared nodes of a connected cluster | The connected cluster | `destination.cluster`, one StackInstance covers every tenant on those nodes |

The Stack reports `Healthy` when every agent pod is ready. `Healthy` does not by itself prove
the agent reached Stealthium. See [Verify](#verify).

## Requirements

- vCluster Platform 4.12 or later.
- A Stealthium workspace, its API key, and the registry robot account Stealthium issued for your
  organization. Both come from the Stealthium console; the robot account pulls the chart and the
  agent image.
- A ProjectSecret named `stealthium-registry` in the project, with keys `username` and
  `password` holding the robot account. The Platform controller pulls the chart itself and reads
  chart credentials only from a ProjectSecret, never from parameters. [Install](#install) creates
  it. The App names project `default`; for another project, change `project:` under
  `usernameRef` and `passwordRef` in `apps/01-agent.yaml` before applying.
- Linux nodes with an NVIDIA driver. The agent reads the host driver through a host mount. A node
  without a driver still runs the agent, with the GPU probes off.
- Outbound HTTPS from the Platform to `registry.backend.stealthium.io` for the chart, and from
  the nodes to the same registry for the image and to Stealthium's endpoint for reporting. The
  agent resolves that endpoint through cluster DNS, so the nodes need a reachable CoreDNS.
- The agent is privileged: it mounts the host filesystem read-only. A
  destination with an admission policy that forbids privileged pods in `stealthium` will not
  schedule it.

A tenant cluster whose nodes need the NVIDIA GPU Operator installed first can combine this
Stack with the [NVIDIA GPU Operator Community Stack](../nvidia-gpu-operator/). This Stack does
not install a driver or a device plugin.

## Files

| File | What it is |
| --- | --- |
| `apps/00-secrets.yaml` | App `stealthium-agent-secrets`: the two Secrets, from parameters. |
| `apps/01-agent.yaml` | App `stealthium-agent-daemonset`: the chart install. |
| `stacktemplate.yaml` | The `stealthium-agent` StackTemplate. |
| `example/stackinstance.yaml` | Installs the agent in an existing tenant cluster with private nodes. |
| `example/stackinstance-connected-cluster.yaml` | Installs the agent in a connected cluster. |
| `test-manifests.sh` | Static checks. |

Every object carries the label `app.kubernetes.io/part-of: stealthium-agent-stack`.

## Configure parameters

StackTemplate `stealthium-agent`:

| Parameter | Label in the UI | Required | Default | Description |
| --- | --- | --- | --- | --- |
| `registryUsername` | Registry username | yes | | The robot account for `registry.backend.stealthium.io`. Pulls the chart and the image. |
| `registryPassword` | Registry password | yes | | The robot account's token. |
| `apiKey` | Stealthium API key | yes | | The workspace API key. It decides which Stealthium workspace the agent reports to. |
| `nodeSelector` | Node selector | no | empty | Comma-separated `key=value` node labels. Empty installs the agent on every node of the destination. Set it to the label your GPU NodeProfile stamps, for example `workload.vcluster.com/class=gpu`, to keep the agent off CPU-only nodes. |
| `agentValues` | Agent chart values | no | empty | Stealthium agent Helm chart values as YAML. Each top-level key you set replaces the Stack's default for that key. |

The Stack sets these chart values itself: `rbac.create: true`, which the pod and namespace
attribution depends on; `stealthium.existingSecret` and `imagePullSecrets`, pointing at the two
Secrets the `secrets` task creates; and `gpu.enabled: true`. With a `nodeSelector` it also sets
`gpu.gpuNodesOnly: true` and replaces the chart's default selector, which matches a GKE-only
label. `agentValues` can override any of them.

Two values are commonly needed in `agentValues`:

```yaml
# Ubuntu 22.04 nodes: the agent's libc floor is newer than the host's. Point it at the host's
# NVIDIA libraries without putting the host's libc on the path.
extraEnv:
  - name: LD_LIBRARY_PATH
    value: /host-usr/local/lib
```

`extraEnv` replaces the chart's default list, so keep every entry you need in one block.

The chart version is not a parameter and is not pinned. Stealthium publishes the agent as a
rolling release; each reconciliation installs the newest chart.

## Install

Connect `kubectl` to the Platform management API, create the chart-pull ProjectSecret, then apply
the Apps and the StackTemplate:

```bash
vcluster platform connect management

kubectl create -f - <<EOF
apiVersion: management.loft.sh/v1
kind: ProjectSecret
metadata:
  name: stealthium-registry
  namespace: p-default
spec:
  displayName: Stealthium chart registry
  data:
    username: $(printf %s "$REGISTRY_USERNAME" | base64)
    password: $(printf %s "$REGISTRY_PASSWORD" | base64)
EOF

kubectl apply -f apps/
kubectl apply -f stacktemplate.yaml
```

The same robot account goes into the `registryUsername` and `registryPassword` parameters below:
the ProjectSecret serves the Platform's chart pull, the parameters serve the kubelet's image pull.

Then choose the destination. Fill in the three credentials first:

```bash
# A tenant cluster with private nodes. Set the project namespace and the cluster name.
kubectl apply -n p-default -f example/stackinstance.yaml

# A connected cluster whose nodes the tenant clusters share.
kubectl apply -n p-default -f example/stackinstance-connected-cluster.yaml
```

You can also install it from the Platform UI. Open the destination cluster, then its **Stacks**
tab, then **Install Stack**, and pick **Stealthium GPU security agent**; the three credentials are
asked for under **Credentials**. The destination's Stacks tab is reached through **Clusters** for a
virtual cluster, and through **Control Plane Clusters** for a connected cluster. A Stack installed
from the CLI appears on that same tab, so either path can inspect it afterward.

## Verify

On the Platform:

```bash
kubectl get stackinstance stealthium-agent -n p-default \
  -o jsonpath='{.status.phase}{"\n"}{range .status.tasks[*]}{.name}{"\t"}{.phase}{"\t"}{.message}{"\n"}{end}'
```

In the destination cluster, the release name carries the Stack's hash, which is the sign that
the Platform installed it:

```bash
kubectl -n stealthium get daemonset,pods -o wide
helm -n stealthium list
```

Then registration, from an agent's own log. `host_id` is the identity the Stealthium console
shows for the node; match on it, not on the hostname:

```bash
kubectl -n stealthium logs -l app.kubernetes.io/name=stealthium-agent --tail=200 \
  | grep -E 'host_id|session .* registered|libcuda'
```

In the Platform UI, the installed Stack shows on the destination cluster's **Stacks** tab
(**Control Plane Clusters** for a connected cluster): `Healthy`, with the task graph and a
per-task table, whether it was installed from the UI or the CLI.

A GPU node that joins after the install needs no action. The DaemonSet schedules the agent on
it when it becomes Ready, and the StackInstance stays `Healthy` throughout.

## Upgrade

A parameter change on the StackInstance re-renders the task and upgrades the release: the
instance goes `Progressing`, then `Healthy`, and the DaemonSet rolls, measured at 15 seconds. That
is also how a credential is rotated; the `secrets` task rewrites the Secret and the `agent` task
restarts the DaemonSet.

Editing `apps/01-agent.yaml` and applying it does not re-render a running StackInstance by itself.
Change any parameter on the instance afterwards, or delete the task's AppInstance in the project
namespace and let the Platform recreate it.

A failed upgrade leaves the running agent untouched: the task shows `Failed`, the DaemonSet keeps
its previous generation, and the Platform retries on its own, within about a minute and again
within about five. Once the cause is fixed, the pending change lands on the next retry.

The chart is not pinned, so a new agent release arrives on the next re-render. Parameters are
also handed to the chart as Helm values, so `helm get values` in the destination shows them; the
release Secret sits in the same namespace, and under the same access, as the two Secrets the
Stack creates.

## Remove

```bash
kubectl delete stackinstance stealthium-agent -n p-default
```

This removes the Helm release, the DaemonSet, the ClusterRole and ClusterRoleBinding, and the
two Secrets. The empty `stealthium` namespace stays, and so do the ProjectSecret, the Apps and the
StackTemplate on the Platform. The node stays listed in the Stealthium console until its
retention window passes.

## Troubleshooting

**The task failed.** The task message on the StackInstance carries the error. See
[Verify](#verify). For the `agent` task it usually reads `the error is withheld because it can
quote the value of a password parameter`: the Platform hides any error from a task that receives
a password parameter. The real error is in the Platform controller's log, keyed by the
AppInstance name from the StackInstance status:

```bash
kubectl get stackinstance stealthium-agent -n p-default \
  -o jsonpath='{range .status.tasks[*]}{.name}{"\t"}{.applicationName}{"\n"}{end}'
kubectl -n vcluster-platform logs deploy/loft | grep <applicationName> | grep ERROR | tail -3
```

| Symptom | Cause | Fix |
| --- | --- | --- |
| Controller log: `retrieve app username ref project secret`, task `agent` failed | The `stealthium-registry` ProjectSecret is missing, or is in a different project than the one named in `apps/01-agent.yaml`. | Create it in the project (see [Install](#install)), or fix `project:` in the App. |
| Controller log: `helm login: authenticating to "registry.backend.stealthium.io" ... 401`, task `agent` failed | The robot account in the ProjectSecret is wrong or has expired. A robot account past its expiry authenticates and is granted nothing. | Check the account in the Stealthium console, then update the ProjectSecret. The next retry picks it up. |
| Controller log: `function "<name>" not defined`, task `agent` failed | A template function the Platform does not provide, after an edit to `apps/01-agent.yaml`. The Platform's function set is smaller than Helm's: `merge` and `mergeOverwrite`, for example, are not in it. | Use `range` and `set`, as the App does. |
| `ImagePullBackOff` on the agent pods, task `agent` waiting | Same cause, on the image pull by the kubelet. | Same fix. |
| Task `secrets` failed with `registryUsername, registryPassword and apiKey are all required` | A credential parameter is empty. | Set all three. |
| Task `agent` failed with `agentValues is not valid YAML` | The override block does not parse. | Fix the YAML. A running agent is not touched while the task is failed. |
| Agent pods pending on a node | A privileged-pod admission policy, or a `nodeSelector` that matches no node. | Check the pod events. |
| Agent pod running, `Connecting to CnC ... Connection timed out`, restarts | Cluster DNS is not reachable from that node. | Give the node a route to a CoreDNS endpoint, then delete the pod. |
| `request is blocked because license limits are exceeded` when creating a tenant cluster | The Platform's license does not allow another tenant cluster. | Target a connected cluster with `example/stackinstance-connected-cluster.yaml`, or free a tenant cluster. |

## Test changes

```bash
./test-manifests.sh
```

Tested on vCluster Platform 5.0.1 with vCluster CLI 0.38.0, against a connected GKE cluster:
install (Healthy in 20 seconds), a parameter update (DaemonSet rolled in 15 seconds), a failed
upgrade with a wrong chart credential (running agent untouched, healed on the Platform's own retry
after the credential was fixed), a T4 node joining after the install (covered within 60 seconds,
NVML and CUDA probes attached, registered), removal (nothing left in the destination but the empty
namespace), and a clean reinstall (Healthy in 22 seconds). The agent itself is also verified
inside a tenant cluster with private nodes on an NVIDIA H100 node.

## Support

- [Stealthium documentation](https://docs.stealthium.io)
- [Stealthium](https://stealthium.io)
