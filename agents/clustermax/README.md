# ClusterMAX requirement tree

Stack-agnostic mirror of the ClusterMAX evaluation, one file per evaluator item, with an
executable probe beside it and a coverage row per stack. Two loops run on it:

- **Regression.** `suites/<stack>-regression.yaml` lists check ids that must stay green.
  `tools/clustermax-run.sh` runs their probes against a kubeconfig and writes a report.
- **New requirements.** A new ClusterMAX item or Linear ticket becomes a check file with status
  `gap`, a stub probe that skips, and a coverage row. It shows in the matrix until covered.

## Layout

```
source.md        version snapshot: which ClusterMAX pages, when, URLs
criteria/        one file per ClusterMAX criteria dimension, linking Key Requirements to check ids
checks/<page>/<section>/<item>.md     the check files (page = expectations page or criteria-<dim>)
probes/<page>/<section>/<item>.sh     the probes; lib.sh holds the contract and helpers
suites/<name>.yaml                    lists of check ids
coverage/<stack>.md                   generated matrix per stack
```

## Check file

```yaml
---
id: health-checks.4-active-gpu.dcgm-diag-r3     # equals the path under checks/
clustermax:
  version: "3.0"
  page: expectations/health-checks
  section: "4. Active: GPU Diagnostics and Performance"
  item: "DCGM diagnostic level 3 with extensive testing (EUD)"
  evaluator_check: "dcgmi diag -r 3"             # may be empty
criteria: [monitoring.health-checks.active]      # anchors in criteria/*.md
probe: probes/health-checks/4-active-gpu/dcgm-diag-r3.sh   # or: manual
coverage:
  fleet-observability: {status: covered, where: "apps/05-health-checks.yaml", issue: ""}
---
```

Body sections: What the evaluator looks for, Our pass definition, Notes.

Status vocabulary: `covered`, `partial` (something exists, the evaluator would still find a
gap), `gap` (nothing; needs an issue or "No owner" in Notes), `out-of-scope` (with the reason;
probe is `manual`), `unknown`.

## Probe contract

A probe prints one JSON line `{"id","status","evidence"}` and exits 0 pass, 1 fail, 2 skip.
`KUBECONFIG` points at the cluster under test; `MONITORING_NS` defaults to `monitoring`.
Helpers in `probes/lib.sh`: `prom_query` (tenant Prometheus through the API server proxy),
`rule_exists`, `dashboard_has`, `pods_ready`. A probe for a `partial` check passes when the
partial coverage is present and says what is missing in its evidence.
