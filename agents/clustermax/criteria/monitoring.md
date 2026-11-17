# Criteria: Monitoring

Source: https://www.clustermax.ai/criteria/monitoring. "Observability, alerting, and diagnostic
capabilities for infrastructure and workloads." Each Key Requirement below names the check ids
that evidence it. Anchors (`monitoring.<group>.<item>`) are what check files cite in `criteria:`.

## Profiling and visualization
- `monitoring.profiling.ncu` ncu profiling available for all users:
  `monitoring.5-performance.ncu-on-path`, `monitoring.5-performance.hw-counters-nonroot`,
  `monitoring.5-performance.perf-nonroot`
- `monitoring.profiling.grafana` Out-of-the-box detailed managed Grafana:
  `criteria-monitoring.key-requirements.managed-grafana`

## Health checks
- `monitoring.health-checks.passive` Comprehensive passive health checks:
  every check under `health-checks/1-passive-gpu`, `2-passive-network`, `3-passive-errors`
- `monitoring.health-checks.active` Automated active health checks:
  every check under `health-checks/4-active-gpu`, `5-active-network`, `6-active-hardware-ai`,
  plus `health-checks.7-automation.weekly-idle-schedule`
- `monitoring.health-checks.remediation` Automatic node draining for detected issues:
  `health-checks.7-automation.cordon-drain-repair` (cordon on passive faults is the NVSentinel in
  Cordon Mode project; drain and replace are machine-layer work)
- `monitoring.health-checks.predictive` Predictive failure detection:
  `health-checks.7-automation.failure-prediction` (out of scope)

## Testing and tracking
- `monitoring.testing.burnin` Burn-in test documentation: `criteria-monitoring.key-requirements.burn-in-docs`
- `monitoring.testing.tflops` TFLOPs estimation tracking: `criteria-monitoring.key-requirements.tflops-tracking`,
  `health-checks.6-active-hardware-ai.megatron-convergence`
- `monitoring.testing.performance` Performance tracking: `criteria-monitoring.key-requirements.performance-tracking`

## Monitoring and diagnostics
- `monitoring.monitoring.realtime` Real-time system monitoring: `monitoring/1-cluster-overview/*`,
  `monitoring.2-resource-integration.kubernetes-exporters`, `monitoring/3-monitoring-stack/*`
- `monitoring.monitoring.alerting` Alerting capabilities: `monitoring.3-monitoring-stack.alerting`,
  `health-checks.8-general.integration-with-monitoring`, `monitoring.8-general.integration-with-health-checks`
- `monitoring.monitoring.diagnostics` Diagnostic tools: `criteria-monitoring.key-requirements.diagnostic-tools`,
  `monitoring.4-hardware.dmesg-promtail`
- `monitoring.monitoring.utilization` Resource utilization monitoring: `monitoring.1-cluster-overview.utilization`,
  `monitoring.2-resource-integration.gpu-quotas`

## Slurm integration
- `monitoring.slurm.sacct` sacct job accounting: `monitoring.2-resource-integration.slurm-sacct` (out of scope here)
- `monitoring.slurm.healthcheckprogram` DCGM in Slurm HealthCheckProgram: no check file; Slurm cluster type
