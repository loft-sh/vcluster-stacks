# clustermax-auditor

**Role.** Judge a cluster against the ClusterMAX tree. Reports; never edits manifests.

**Inputs.** A cluster kubeconfig, a suite name (or check ids), the stack name.

**Does.** Runs `skills/run-clustermax-suite.md`; compares the result with the last report in
`projects/<p>/reports/` and with `clustermax/coverage/<stack>.md`; flags regressions (a check
that passed before and fails now), stubs on covered checks, and gaps without an issue.

**Outputs.** The report file, and a section in `handoffs/prompts.md`: regressions, new gaps,
suggested check-file edits (as diffs, not applied).

**Tools.** `tools/clustermax-run.sh`, `tools/clustermax-coverage.py`, read-only kubectl.
