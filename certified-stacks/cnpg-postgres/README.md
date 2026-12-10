# PostgreSQL (CloudNativePG) Certified Stack

This stack gives a tenant's cluster its own PostgreSQL database. It installs the
[CloudNativePG](https://cloudnative-pg.io/) operator and a single-instance PostgreSQL `Cluster`
in the tenant's cluster, waits until the database accepts connections, and publishes the
connection URI and password as sensitive stack outputs.

The files in this directory are the source manifests for the `cnpg-postgres` StackTemplate and
the `cnpg-postgres-tenant` VirtualClusterTemplate.

## Architecture

The `cnpg-postgres` StackTemplate has three App tasks, in order:

- `operator` installs the `cloudnative-pg` Helm chart, version `0.29.2` (operator `1.30.2`), from
  `https://cloudnative-pg.github.io/charts` into the `cnpg-system` namespace as Helm release
  `cnpg-operator`, with its CRDs. Helm waits up to 10 minutes for the operator Deployment. The task
  is an inline App in the StackTemplate, not an App in `apps/`, so its release name can be fixed:
  the chart keeps its CRDs on uninstall, and a fixed release name lets a later install adopt them.
- `database` creates a CNPG `Cluster` named `postgres` in the `postgres` namespace with one
  instance, image `ghcr.io/cloudnative-pg/postgresql:<postgresVersion>`, one database
  `<databaseName>` owned by `<databaseOwner>`, and a volume of `<storageSize>`.
- `ready` is the readiness gate: a Job, run as a Helm post-install and post-upgrade hook, that
  waits until `pg_isready` succeeds against `postgres-rw.postgres.svc:5432` and a login with the
  generated credentials runs `select 1`. The stack reports `Healthy` only after this Job completes.

CloudNativePG generates the Secret `postgres-app` in the `postgres` namespace (`username`,
`password`, `host`, `port`, `dbname`, `uri`, and more). The `ready` task reads two of its keys as
sensitive outputs, and the StackTemplate publishes them:

| Published output | Source | Sensitive |
|---|---|---|
| `uri` | Secret `postgres/postgres-app`, key `uri` | yes |
| `password` | Secret `postgres/postgres-app`, key `password` | yes |

Read them through the `stackinstances/outputs` subresource; they never appear in `status`.
Workloads in the tenant's cluster can mount the `postgres-app` Secret directly.

The namespace and the `Cluster` name are fixed, because the outputs read the Secret by name. One
stack instance runs per tenant's cluster: a second one fails on the `cnpg-operator` release, which
the first one owns.

The operator runs in each tenant's cluster, so each tenant has its own operator and CRD version
and upgrades on its own schedule. The stack assumes trusted tenants (internal teams, dev, test,
CI/CD) on shared nodes. For external or untrusted tenants with Kubernetes access, use a tenant
cluster template with private nodes.

The `cnpg-postgres-tenant` VirtualClusterTemplate creates a tenant cluster with a `deploy.stacks`
entry named `cnpg-postgres` that references the `cnpg-postgres` StackTemplate with
`prunePolicy: Prune`. It asks for `databaseName`, `storageSize` and `postgresVersion`, and uses the
defaults for the rest.

## Requirements

- vCluster Platform 5.1 or later. The tenant cluster template also needs vCluster 0.37 or later
  for `deploy.stacks`.
- A default StorageClass in the tenant's cluster, or set `storageClass`.
- Outbound HTTPS from the nodes to `ghcr.io` for the operator and PostgreSQL images, and from the
  Platform to `cloudnative-pg.github.io` for the chart.

## Files

| File | What it is |
|---|---|
| `stacktemplate.yaml` | the `cnpg-postgres` StackTemplate, including the inline `operator` task |
| `virtualclustertemplate.yaml` | the `cnpg-postgres-tenant` VirtualClusterTemplate |
| `apps/02-database.yaml` | App `cnpg-postgres-database`: the PostgreSQL `Cluster` |
| `apps/03-ready.yaml` | App `cnpg-postgres-ready`: the readiness gate Job |
| `example/stackinstance.yaml` | install into an existing tenant's cluster |
| `example/tenant-cluster-with-postgres.yaml` | a tenant cluster from the template |
| `test-certified-manifests.sh` | static checks |

## Configure parameters

| Parameter | Default | Validation | What it sets |
|---|---|---|---|
| `databaseName` | `app` | `^[a-z_][a-z0-9_]{0,62}$` | the database CNPG creates at bootstrap |
| `databaseOwner` | `app` | same | the role that owns the database |
| `storageSize` | `1Gi` | `^[1-9][0-9]*(Mi\|Gi\|Ti)$` | the volume size |
| `postgresVersion` | `17` | one of `16`, `17`, `18` | the PostgreSQL image's major version |
| `storageClass` | empty | none | the StorageClass; empty uses the default |

`databaseName`, `databaseOwner` and `postgresVersion` take effect only at bootstrap: changing them
on a running instance does not rename the database or upgrade PostgreSQL in place. See "Known
limitations".

## Install

vCluster Platform bundles certified stacks: the Apps, the StackTemplate and the template appear in
the management API without applying anything. Projects must allow the `cnpg-postgres`
StackTemplate (`allowedTemplates` entry `kind: StackTemplate`, `group: storage.loft.sh`).

### Create a tenant cluster with PostgreSQL

Pick the **Tenant cluster with PostgreSQL** template when you create a cluster, or apply
`example/tenant-cluster-with-postgres.yaml` in a project namespace.

### Install into an existing cluster

Edit `example/stackinstance.yaml` (destination, owner, parameters) and apply it in the project
namespace that owns the tenant's cluster:

```bash
kubectl apply -n p-default -f example/stackinstance.yaml
```

## Verify

```bash
# The stack and its tasks
kubectl get stackinstances.management.loft.sh -n p-default
kubectl get stackinstance.management.loft.sh <name> -n p-default -o jsonpath='{.status.phase}'

# The published outputs (sensitive)
kubectl get --raw "/apis/management.loft.sh/v1/namespaces/p-default/stackinstances/<name>/outputs"

# Inside the tenant's cluster
vcluster platform connect vcluster <cluster> --project default -- \
  kubectl -n postgres get cluster.postgresql.cnpg.io postgres
```

## Upgrade

Edit the chart version of the `operator` task in `stacktemplate.yaml`, or set a new `postgresVersion` for new instances. CNPG
supports in-place minor upgrades through the image tag; major upgrades need CNPG's
`pg_upgrade`-based procedure or a dump and restore, which this stack does not automate.

## Remove

Delete the StackInstance, or remove the `deploy.stacks` entry, or delete the tenant's cluster.
With `prunePolicy: Prune` the Platform uninstalls the three Apps in reverse order. The CNPG
`Cluster` owns its PersistentVolumeClaim, so the volume and its data are deleted with it. Back up
the database first if you need the data.

What survives removal from a tenant's cluster that is kept:

- the CloudNativePG CRDs (`*.postgresql.cnpg.io`): the chart marks them
  `helm.sh/resource-policy: keep`. Delete them by hand once no `Cluster` uses them.
- the `cnpg-system` and `postgres` namespaces, if empty.
- a failed `cnpg-postgres-ready` Job, if the last gate run failed. A successful one deletes itself.

Deleting the tenant's cluster removes all of it.

## Known limitations

- One database instance, no replicas, no backups. Configure CNPG backups yourself if needed.
- `databaseName`, `databaseOwner` and `postgresVersion` apply only at bootstrap.
- Growing `storageSize` works only when the StorageClass allows volume expansion.
- The namespace `postgres` and the `Cluster` name `postgres` are fixed.
- One stack per tenant's cluster (Helm release `cnpg-operator`).
- The CRDs survive removal. A later install adopts them only if they belong to release
  `cnpg-operator` in `cnpg-system`, which every install of this version uses.

## Test changes

```bash
bash certified-stacks/cnpg-postgres/test-certified-manifests.sh
python3 catalog/stackcatalog.py check
```
