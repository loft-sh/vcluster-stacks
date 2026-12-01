# Agent Sandboxes - Secure and isolated sandboxes for your AI Agents

AI agents write and run code nobody has reviewed: generated Python, shell commands,
a browser following whatever links it finds. Run that next to your other workloads
and one bad or hijacked step can read their secrets, reach internal services or the
cloud metadata endpoint, or take down the node. Agents need a sandbox: a short-lived,
isolated place to run code that can be thrown away afterwards.

This project provides those sandboxes with vCluster. Each team or agent fleet gets
its own tenant cluster with private nodes from a node provider of your choice,
created from a template in the vCluster Platform UI. Inside it, the
[Kubernetes Agent Sandbox](https://agent-sandbox.sigs.k8s.io) hands out sandboxes on
demand, each one running under vNode and fenced in by policy.

**What you get**

- **Sandboxes in seconds.** A warm pool keeps pre-started sandboxes ready, so an agent
  claiming one adopts a running pod instead of waiting for a cold start. Each cluster
  offers one of two official sandbox types, picked when you create it: a Python
  runtime or Chromium.
- **Isolation in layers.** Every sandbox runs under vNode in its own user namespace, so
  root inside it is an unprivileged user on the node. An admission policy rejects any
  sandbox that is not on vNode or not hardened (non-root, all capabilities dropped,
  no host access, resource limits set). A NetworkPolicy admits traffic only from the
  Sandbox Router and allows public egress only, with private ranges and the cloud
  metadata endpoint blocked, or no egress at all.
- **Capacity that follows demand.** Sandbox nodes are autoscaled by the node provider
  you pick, added for pending sandboxes and removed once empty. System
  components stay on one always-on base node, so sandbox nodes really do empty out.

**How it fits together**

1. A **NodeProvider** you already have on the platform creates the nodes: cloud VMs,
   bare metal or KubeVirt, as long as they meet vNode's requirements.
2. A **tenant cluster template** (`Agent Sandbox (Private Nodes)`) creates a tenant
   cluster with private nodes from that provider: one base node plus an autoscaled
   sandbox pool, with the provider and both node types picked as parameters.
3. The **Stack**, declared by the template, installs everything inside that cluster
   as soon as it is up, in dependency order, and verifies the result. See [What the Stack does](#what-the-stack-does).
4. **Agents** claim sandboxes with the Agent Sandbox SDK, using the namespace and warm
   pool the Stack publishes as outputs:

   ```python
   from k8s_agent_sandbox import SandboxClient
   from k8s_agent_sandbox.models import SandboxLocalTunnelConnectionConfig

   client = SandboxClient(connection_config=SandboxLocalTunnelConnectionConfig())
   sandbox = client.create_sandbox(warmpool="python-pool", namespace="agent-sandboxes")
   try:
       print(sandbox.commands.run("python3 -c 'print(6 * 7)'").stdout)
   finally:
       sandbox.terminate()   # releases the claim; the warm pool refills
   ```

   [`data-analytics-agent/agent.py`](data-analytics-agent/agent.py) is a complete
   example: a LangChain agent on Amazon Bedrock that analyzes a spreadsheet with
   pandas inside a sandbox. It brings no model of its own; set `BEDROCK_MODEL_ID` to
   a Bedrock model or inference profile that supports tool use:

   ```bash
   cd data-analytics-agent
   uv sync                                   # Python 3.11+, deps from uv.lock
   export AWS_PROFILE=<profile> KUBECONFIG=<tenant-cluster-kubeconfig>
   export BEDROCK_MODEL_ID=<model-or-inference-profile-id>
   uv run python agent.py data.xlsx "Which region had the highest revenue?"
   ```

   `data.xlsx` is a sample sales workbook to ask questions about. See
   [Smoke test](#smoke-test) for running several agents at once.

**What's in this folder**

| Path | What |
| --- | --- |
| `manifests/virtualclustertemplate.yaml` | VirtualClusterTemplate `agent-sandbox-private-nodes`: the tenant cluster, its node pools and parameters, for any NodeProvider |
| `manifests/agent-sandbox-stack-template.yaml` | StackTemplate `agent-sandbox`: everything installed inside the tenant cluster |
| `data-analytics-agent/agent.py` | Example agent that claims a Python sandbox and analyzes a spreadsheet in it |
| `data-analytics-agent/run_agents.py` | Smoke test: runs several agents at once against the warm pool |
| `data-analytics-agent/data.xlsx` | Sample sales workbook the agents analyze |
| `data-analytics-agent/pyproject.toml`, `uv.lock` | The agents' Python project, for `uv sync` |

## What the Stack does

The `agent-sandbox` Stack turns a fresh tenant cluster with private nodes into a
place where AI agents run untrusted code safely. An agent asks for a sandbox, gets an
isolated pod from a pool of pre-started ones within seconds, runs its code in it,
and releases it when done. Every sandbox runs in its own user namespace under vNode,
so a container escape lands in the vNode rather than on the node, and it is fenced in
by admission policy, NetworkPolicy and quotas.

It installs, in dependency order:

| Component | Why it is needed |
| --- | --- |
| **NetworkPolicy enforcement** | Sandbox isolation relies on NetworkPolicy, so the Stack makes sure something enforces it: Calico as the CNI on a cluster without one, the cluster's own CNI if it already enforces NetworkPolicy, or [kube-network-policies](https://kube-network-policies.sigs.k8s.io) next to Flannel, which does not. See [Where it runs](#where-it-runs). |
| **vNode** | The sandbox runtime (RuntimeClass `vnode`). Gives each sandbox its own user namespace and UID range, so root in a sandbox is not root on the node. |
| **Agent Sandbox controller** | The upstream Kubernetes Agent Sandbox controller and its CRDs: `Sandbox`, `SandboxTemplate`, `SandboxWarmPool`, `SandboxClaim`. |
| **Sandbox Router** | The data-plane proxy agents reach sandboxes through. Only the agent namespace may call it. |
| **Guardrails** | A ValidatingAdmissionPolicy that rejects any sandbox not on vNode or not hardened, plus a quota, limits and least-privilege RBAC for the agent service account (`agent` in the `agents` namespace, both created by the Stack): it may claim sandboxes and port-forward to the Sandbox Router and to Chrome sandboxes, nothing else. |
| **Sandbox template and warm pool** | One official sandbox, either a Python runtime (port 8888) or Chrome with the DevTools Protocol (port 9222), and its warm pool (`python-pool` or `chrome-pool`). Claims go through the warm pool: one that finds it empty starts a sandbox cold. |

Around these, a few short-lived jobs make the install reliable rather than adding
anything that keeps running. Before anything is installed, a cluster check picks how
NetworkPolicy is enforced and stops the install with every problem it finds: a CNI
it cannot identify, a `systemNodeRole` label no node carries, or (with Calico) node
pod CIDRs outside the pod CIDR. The other jobs allow host networking for Calico and
vNode where the node provider restricts it (the Auto Nodes AWS provider installs such
an admission policy; elsewhere this step does nothing), wait for the network and vNode
to be ready, check the nodes' kernel and container runtime, and verify at the end
that sandboxes really run under vNode, that NetworkPolicy is enforced (the router
answers the agent namespace and refuses `kube-system`), and that the admission
policy rejects a privileged sandbox.

Until a CNI is running, `kubectl logs` cannot reach the nodes ("No agent available").
The install jobs that run that early copy the end of their log into the pod status
when they fail, so read it there instead, for example for the cluster check:

```bash
kubectl -n kube-system get pods -l job-name=agent-sandbox-cluster-check \
  -o jsonpath='{range .items[*]}{.status.containerStatuses[0].state.terminated.message}{"\n"}{end}'
```

Deleting the Stack runs a teardown that removes the sandboxes, then the controller
and vNode in a safe order. Calico or kube-network-policies stays, because it is the
cluster's network policy enforcement; it goes with the cluster. The Agent Sandbox
CRDs, the `agents` namespace with its `agent` service account, and the now empty
namespaces stay too.
The teardown never blocks the deletion. If a step fails, or vNode has to stay
because sandbox pods are still running, it records that in the ConfigMap
`kube-system/agent-sandbox-teardown-result` (`status: incomplete` and the failed
steps), so check it after deleting the Stack.

The Stack publishes `sandboxNamespace`, `warmPoolName`, `routerClusterIP` and
`warmPoolReady` as outputs, which is what an agent needs to claim a sandbox.

## Where it runs

The sandbox stack is not tied to a cloud or to the template in this folder. The
Stack installs onto any tenant cluster whose nodes meet vNode's requirements (below),
wherever those nodes come from: a public cloud, bare metal or VMs.

It works with the cluster's CNI. The `networkPolicyMode` parameter (default `auto`)
decides how sandbox NetworkPolicies are enforced:

| Cluster's CNI | `auto` picks | What the Stack installs |
| --- | --- | --- |
| None yet | `calico` | Calico as the CNI. Its IP pool is the cluster's own pod CIDR (`networking.podCIDR`, read from `kube-system/kubeadm-config`) unless you set the `podCIDR` parameter. |
| Calico, Cilium, Canal, Antrea, kube-router or Weave Net | `existing` | Nothing: the CNI already enforces NetworkPolicy. |
| Flannel (the vCluster default) | `kube-network-policies` | kube-network-policies next to Flannel, which does not enforce NetworkPolicy. |
| Anything else | stops | Nothing. Set `networkPolicyMode` to `existing` if the CNI enforces NetworkPolicy, or to `kube-network-policies`. |

kube-network-policies runs fail-closed: if its daemon crashes, pod traffic on that
node is dropped rather than let through unfiltered. When the daemon stops
gracefully, for example during a rollout, it removes its rules first, so a node goes
without NetworkPolicy enforcement for the few seconds until it restarts. If that gap
matters, create the cluster without Flannel so it gets Calico. The
`kubeNetworkPoliciesVersion` parameter pins its image tag.

The `systemNodeRole` parameter is empty by default, so system components can run on
any node. The template in this folder sets it to `base`, its always-on node, so the
autoscaled sandbox nodes hold nothing but sandboxes and can be removed when empty.

The template in `manifests/virtualclustertemplate.yaml` works with any NodeProvider:
pick the provider and two of its node types when you create a cluster (see
[Create a tenant cluster](#apply-the-platform-objects)). The one infrastructure
detail it fixes is the control plane's load balancer, annotated for an EKS control
plane cluster; change those annotations if yours runs elsewhere.

The Stack has been tested on AWS with EC2 private nodes, once with Flannel
(kube-network-policies) and once without a CNI (Calico), including a teardown on
the Flannel cluster.

## How-to

### Prerequisites

- vCluster Platform, with a license that includes vNode.
- A NodeProvider on the platform (`kubectl get nodeproviders` on the management API)
  with at least one node type of 2 vCPUs and 8 GiB or more for the base node.
- Nodes that meet the
  [vNode requirements](https://www.vnode.com/docs/installation/requirements):

  | Requirement | Minimum | How to verify |
  | --- | --- | --- |
  | Linux kernel | 6.1+ (6.3+ recommended for full id-mapped tmpfs support) | `uname -r` |
  | cgroup | v2 (v1 is not supported) | `stat -fc %T /sys/fs/cgroup/` returns `cgroup2fs` |
  | containerd | 1.7 or 2.0 | `containerd --version` |
  | Kubernetes | 1.24+ | `kubectl version` |

  `cri-dockerd` (Docker Desktop, OrbStack) and `cri-o` (OpenShift) are not
  supported. On managed Kubernetes: EKS needs the `AmazonLinux2023` AMI family
  (not Auto Mode, not Bottlerocket), GKE is supported except Autopilot, and AKS
  needs Kubernetes 1.32.0+ with `--os-sku AzureLinux`.

  The Stack's preflight job stops the install if a node runs a kernel older than
  6.1 or a runtime other than containerd, and warns on a containerd version outside
  1.7 or 2.0. It does not check the cgroup version.

### Apply the platform objects

```bash
vcluster platform connect management
kubectl apply -f manifests/agent-sandbox-stack-template.yaml   # StackTemplate "agent-sandbox"
kubectl apply -f manifests/virtualclustertemplate.yaml         # VirtualClusterTemplate "agent-sandbox-private-nodes"
kubectl get nodeproviders,nodetypes                            # providers and node types to choose from
```

To update one later, use `kubectl replace -f <file>` instead: the platform merges list
fields (`spec.parameters`, `spec.tasks`) by position, so an apply after reordering
entries leaves stale fields behind.

Then create a tenant cluster from **Agent Sandbox (Private Nodes)**, with the node
provider, a base node type (at least 2 vCPUs and 8 GiB) and a sandbox node type from
that provider:

```bash
vcluster platform create vcluster sandboxes --project <project> \
  --template agent-sandbox-private-nodes \
  --set-params nodeProvider=aws-ec2 --set-params baseNodeType=t3.large \
  --set-params sandboxNodeType=t3.medium
```

A node type works with or without its `<provider>.` prefix (`t3.large` or
`aws-ec2.t3.large`). The template
declares the **Agent Sandbox** Stack in its `deploy.stacks`, so it installs on its
own once the cluster is up, with the sandbox type, warm pool size and sandbox
egress you picked. A cluster offers one sandbox type. Agent Sandbox claims must name
a warm pool, so the Stack installs only the chosen type's template and pool. For
both Python and Chrome sandboxes, create one cluster for each. Because the template
declares it, the platform recreates the Stack if you delete it from the cluster; to
remove everything, delete the tenant cluster.

### Smoke test

`data-analytics-agent/run_agents.py` checks the whole path end to end: it starts
several copies of `agent.py` at once, each of which claims its own Python sandbox
from the warm pool, port-forwards to the Sandbox Router, analyzes `data.xlsx` with a
Bedrock model and releases the claim. Each sandbox is held for a minimum lifetime,
so the claims overlap and the warm pool has to refill while they are still in use.

You need [uv](https://docs.astral.sh/uv/), `kubectl` on `PATH`, AWS credentials with
access to a Bedrock model that supports tool use, and a kubeconfig for the tenant
cluster that may create `SandboxClaim`s in `agent-sandboxes` and port-forward to the
router.

Your own admin kubeconfig for the tenant cluster works:

```bash
cd data-analytics-agent
uv sync
export AWS_PROFILE=<profile> AWS_REGION=eu-central-1
export KUBECONFIG=<tenant-cluster-kubeconfig>
export BEDROCK_MODEL_ID=<model-or-inference-profile-id>
```

To run the agents with only the rights the Stack grants agents instead, switch to
the `agent` service account in the `agents` namespace. Run this after the exports
above, while `KUBECONFIG` still points at your admin kubeconfig:

```bash
cp "$KUBECONFIG" agent.kubeconfig
export KUBECONFIG=$PWD/agent.kubeconfig
kubectl config set-credentials agent --token="$(kubectl -n agents create token agent --duration=1h)"
kubectl config set-context --current --user=agent
```

Then run the smoke test:

```bash
uv run python run_agents.py                                         # 4 agents, 30 s minimum per sandbox
uv run python run_agents.py --agents 6 --min-lifetime 60 --stagger 2
```

| Option | Default | Meaning |
| --- | --- | --- |
| `--agents` | 4 | Agents started at once, each with a different question |
| `--min-lifetime` | 30 | Seconds each sandbox is kept after it is ready |
| `--stagger` | 0 | Seconds between agent starts |
| `--xlsx` | `data.xlsx` | Spreadsheet the agents analyze |

Every agent's output is prefixed with its name (`agent-1`, `agent-2`, ...). At the
end a table lists each agent's exit code, how long its sandbox was alive and its
claim. The script exits non-zero if any agent failed, never got a sandbox, or
released it before the minimum lifetime. Each agent labels its claim with
`agents.x-k8s.io/created-by: agent-<n>`, so the runs can be told apart, for example
with `kubectl -n agent-sandboxes get sandboxclaims -L agents.x-k8s.io/created-by`.
