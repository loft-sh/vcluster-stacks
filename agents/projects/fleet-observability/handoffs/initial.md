# Handoff: nvbandwidth health check (2026-11-17)

Goal: close ClusterMAX item `health-checks.4-active-gpu.nvbandwidth` in the Fleet Observability
GPU Stack. Linear issue ENGAPPS-1162 (item 2, "nvbandwidth"), project P-ENGAPPS-1505. Work in
this worktree on branch `engapps-1193-clustermax-agents`. Read `../PROJECT.md` first.

Known:
- Stack at `certified-stacks/fleet-observability`. Active checks live in
  `apps/05-health-checks.yaml`: one dispatcher script, one `job-<check>.yaml` template per check,
  one CronJob per check plus `gpu-healthcheck-weekly`. `gpu-burn` is the model: switch `gpuBurn`
  (default false), image parameter `gpuBurnImage`, pass = exit 0 with the expected output marker.
- Stack-driven AppInstances apply no parameter defaults, so every `.Values.x` read needs
  `| default`.
- Image: NVIDIA publishes no public nvbandwidth image. Use the community build
  `ghcr.io/slapshin/nvbw:cuda-12.8.1` (nvidia/cuda 12.8.1 devel, builds NVIDIA/nvbandwidth from
  source, entrypoint `./nvbandwidth`, workdir `/opt/nvbandwidth`). Set `command` explicitly and
  pass `-t host_to_device_memcpy_ce device_to_host_memcpy_ce`. CUDA 12.8 needs driver 570 or
  newer; the sandbox node satisfies this (checked before the handoff).
- Static tests: `certified-stacks/fleet-observability/test-certified-manifests.sh` asserts the
  exact CronJob set and ConfigMap key list for the health-checks App. Update both.
- Check tree: `agents/clustermax/checks/health-checks/4-active-gpu/nvbandwidth.md` (status gap),
  probe stub `agents/clustermax/probes/health-checks/4-active-gpu/nvbandwidth.sh`, model probe
  `gpu-burn.sh` beside it, suite `agents/clustermax/suites/fleet-observability-regression.yaml`.
- Tools: `python3 agents/tools/clustermax-lint.py`, `python3 agents/tools/clustermax-coverage.py`
  (regenerates `agents/clustermax/coverage/fleet-observability.md`; `--check` verifies).

Done looks like: `nvbandwidth` switch (default false) and `nvbandwidthImage` parameter on the
App; CronJob `gpu-healthcheck-nvbandwidth`; README parameter table, check table, "not covered"
lines and image caveat updated; check file status covered with a pass definition; real probe;
suite includes the id; coverage regenerated; lint, coverage check and static tests exit 0; a
`prompts.md` section for the verifier. Do not apply anything to a Platform or cluster.
