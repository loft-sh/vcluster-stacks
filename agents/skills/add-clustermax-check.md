# Skill: add or update a ClusterMAX check (requirement intake)

Input: a new or changed item on a ClusterMAX page, or a Linear ticket that names one.

1. Find the page and section on clustermax.ai; note the evaluator's command if given.
2. Create `clustermax/checks/<page>/<n-section>/<slug>.md` with the frontmatter from
   `clustermax/README.md`. `id` equals the path. Cite `criteria:` anchors from `criteria/*.md`.
3. Add a coverage row per stack the item concerns. New item: `status: gap` with the Linear issue,
   or `No owner` in Notes if none exists yet. Changed item: update `where` and status.
4. Create `clustermax/probes/<same path>.sh`. Stub (`skip`) is fine for a gap; a `covered` or
   `partial` row needs a real probe.
5. If the check belongs in a stack's regression suite, add its id to `suites/<stack>-regression.yaml`.
6. `python3 agents/tools/clustermax-lint.py && python3 agents/tools/clustermax-coverage.py`.
7. Draft the Linear issue text in `projects/<p>/handoffs/` for `linear-sync`; do not post it.
