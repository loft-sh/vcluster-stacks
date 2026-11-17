# Coverage matrices

One generated file per stack, from the `coverage:` rows in every check file. Regenerate with
`python3 agents/tools/clustermax-coverage.py`; CI-style check with `--check`.

Read it top down: the summary counts say how far a stack is from the evaluator's list; each
section mirrors a ClusterMAX page and section; `Probe` says whether the row is verified by a
real probe (`yes`), a stub that skips, or `manual`.
