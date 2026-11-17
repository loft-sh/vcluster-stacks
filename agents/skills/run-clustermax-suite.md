# Skill: run a ClusterMAX suite

```bash
agents/tools/clustermax-run.sh --kubeconfig <cluster kubeconfig> \
  --suite fleet-observability-regression \
  --report agents/projects/fleet-observability/reports/$(date -u +%Y%m%dT%H%M%SZ).md
```

- Exit 1 means at least one probe failed; read the evidence column, then the check file.
- `skip` lines are stubs or absent hardware. A stub on a `covered` check is a bug: write the probe.
- Single checks: `--id <check-id>` (repeatable). Another namespace: `MONITORING_NS=...`.
- Probes are read-only (`kubectl get`, API proxy queries). They never create Jobs; the active
  checks are verified by presence and configuration, not by running them.
