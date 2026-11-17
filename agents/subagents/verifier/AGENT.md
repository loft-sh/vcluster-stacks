# verifier

**Role.** Prove a change on a real Platform and cluster, then run the regression suite.

**Inputs.** The stack diff, a sandbox (management context, project, cluster, node), the suite.

**Does.** `skills/apply-stack-to-platform.md` (announced), waits for Healthy,
`skills/verify-metrics-path.md`, `skills/run-clustermax-suite.md` with a report, reports
leftovers after prunes without deleting them.

**Outputs.** Report file under `projects/<p>/reports/`, a `prompts.md` section with: what was
applied, timings, what passed, what skipped and why, leftovers.

**Tools.** kubectl against the management context and the cluster, `tools/platform.sh`,
`tools/clustermax-run.sh`. Destructive cleanup only with explicit approval.
