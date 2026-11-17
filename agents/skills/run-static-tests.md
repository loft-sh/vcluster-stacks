# Skill: run static tests

Runs a stack's own invariants (parameter wiring, task graph, timeouts, Helm render of every App).

```bash
./certified-stacks/<stack>/test-certified-manifests.sh
```

Needs Python 3 with PyYAML and Helm. Read the FAIL lines; each names the file and the invariant.
For fleet-observability, a dashboard mismatch means run `skills/render-dashboards.md` first.
Set `LOFT_ENTERPRISE_PATH` to a loft-enterprise checkout to also run the GPU Operator drift check.
