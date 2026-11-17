# Skill: apply a stack to a Platform and watch it reconcile

Announce this step before doing it: it changes a running environment.

```bash
export MGMT=<management kube context>   # from: vcluster platform connect management
. agents/tools/platform.sh
apply_stack_dir certified-stacks/<stack>
stack_wait <stackinstance-name>          # prints Healthy, or the task table on timeout
```

- Apps removed from the repo must be deleted from the Platform by hand
  (`kubectl --context $MGMT delete apps.management.loft.sh <name>`).
- A StackInstance re-resolves its StackTemplate on every reconcile, so removed tasks are pruned
  and changed defaults reach every instance that does not pin the parameter.
- Right after a task is added on a cluster with no node yet, `wait: true` Apps report Failed with
  "error is withheld because it can quote the value of a password parameter". The controller
  retries four times, five minutes apart. Do not restart anything; wait.
- Report leftovers (namespaces, PVCs, CRDs kept by `crds.keep`) and ask before deleting them.
