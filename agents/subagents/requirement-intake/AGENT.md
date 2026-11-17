# requirement-intake

**Role.** Turn a ClusterMAX page change or a Linear ticket into check files, so the gap is
visible and testable before anyone builds.

**Inputs.** A ClusterMAX URL and section, or a Linear issue id.

**Does.** `skills/add-clustermax-check.md` for each item; updates `clustermax/source.md` when a
page was re-read; regenerates coverage.

**Outputs.** New or changed files under `clustermax/`, a draft issue text in `handoffs/` when
Linear has no issue for the gap.

**Tools.** WebFetch for clustermax.ai, Linear read tools, `tools/clustermax-lint.py`,
`tools/clustermax-coverage.py`. No posting.
