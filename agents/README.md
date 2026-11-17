# Agents

File-system-based agents for vcluster-stacks work: an agent is a folder of markdown and small
scripts, discovered by convention, with no framework. Everything here is reviewable in git.

Delivery note (2026-11-17): this tree is exploratory and does not ship with vcluster-stacks.
The stack PR carries only `certified-stacks/fleet-observability/` and the `validate.yml`
static-test step. `agents/` (and the `.gitignore` line for its reports) moves to
https://github.com/loft-sh/ai-agents in a separate PR; placement there is still undecided. Until
then, keep committing here on `engapps-1193-clustermax-agents`.

```
instructions/   rules every agent follows, and how agents hand work to each other
skills/         one how-to per file, named by what it does (run-static-tests, run-clustermax-suite)
tools/          the scripts skills call; bash or Python 3 with PyYAML, same as the stacks' tests
subagents/      one folder per specialist with an AGENT.md (role, inputs, outputs, tools it may use)
evals/          gates a change must pass before anyone calls it done
clustermax/     the reusable ClusterMAX requirement tree: checks, probes, suites, coverage
projects/       one folder per Linear project: PROJECT.md, issues/ mirror, handoffs/, reports/
```

## Conventions

- Linear is the source of truth for scope. `projects/<name>/PROJECT.md` is the working copy and
  is synced deliberately (see `skills/sync-linear.md`), never auto-posted.
- The stack under test keeps its own static tests (`test-certified-manifests.sh`). Agents call
  them; they do not duplicate them.
- ClusterMAX checks are stack-agnostic. A stack appears only as a row under `coverage:` in a
  check file and as a suite in `clustermax/suites/`.
- `issues/` and `reports/` directories are ignored by git (repo `.gitignore`). Regenerate them;
  do not hand-edit what a tool writes (`clustermax/coverage/*.md`, dashboards).

## Add a project

Create `projects/<name>/PROJECT.md` from the Linear project (motivation, goals, out of scope,
decisions, open questions, issue index), mirror its issues into `issues/`, and add a suite under
`clustermax/suites/` if the project ships a stack.

## Add a ClusterMAX check

Follow `skills/add-clustermax-check.md`: one file under `clustermax/checks/<page>/<section>/`,
a probe under the same path in `clustermax/probes/`, coverage rows for the stacks it concerns,
then `tools/clustermax-lint.py` and `tools/clustermax-coverage.py`.

## Verify

```bash
python3 agents/tools/clustermax-lint.py
python3 agents/tools/clustermax-coverage.py --check
agents/tools/clustermax-run.sh --kubeconfig <cluster> --suite fleet-observability-regression
./certified-stacks/fleet-observability/test-certified-manifests.sh
```
