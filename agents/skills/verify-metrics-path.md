# Skill: verify the metrics path end to end

1. StackInstance Healthy, every task Healthy (`stack_status` from `tools/platform.sh`).
2. Collector pods in the cluster (`kubectl -n observability get pods`) and the delivered Secret
   `metrics-writer` present.
3. Gateway on the control plane cluster accepted writes: scrape its own telemetry on port 8888
   (`otelcol_receiver_accepted_metric_points`, `otelcol_exporter_sent_metric_points`, refused 0).
   The fleet Prometheus itself is mTLS only; do not try to query it through a port-forward.
4. Tenant monitoring: `kubectl -n monitoring get pods` shows Prometheus, Alertmanager, Grafana,
   node-exporter, kube-state-metrics; `prom_query` from `clustermax/probes/lib.sh` returns series
   for `DCGM_FI_DEV_GPU_UTIL`.
5. Then run `skills/run-clustermax-suite.md`.
