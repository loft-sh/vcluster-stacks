## stack-author: nvbandwidth (2026-11-17)

Closes `health-checks.4-active-gpu.nvbandwidth` (ENGAPPS-1162 item 2) in the GPU Stack, modeled
on `gpu-burn`. Nothing was applied to a Platform or cluster.

What changed:
- `certified-stacks/fleet-observability/apps/05-health-checks.yaml`: switch `nvbandwidth`
  (boolean, default `"false"`), `nvbandwidthImage` (default `ghcr.io/slapshin/nvbw:cuda-12.8.1`),
  runner key `job-nvbandwidth.yaml`, `nvbandwidth` in `$enabled` and the CronJob dict, header
  comment and App description. Every `.Values` read is guarded with `| default`.
- `stacktemplate-gpu-cluster.yaml` (parameter `nvbandwidth`, Health Checks section; passthrough on
  the `healthchecks` task; header comment) and `apps/02-skip-monitoring.yaml` (Ignored
  declaration): the same wiring `gpuBurn` has, so the switch is reachable from the Stack.
  `nvbandwidthImage` is App-only, like `gpuBurnImage`.
- `test-certified-manifests.sh`: CronJob set and runner key list now include nvbandwidth.
- `README.md`: parameter row, checks table row, "five CronJobs", ClusterMAX coverage row, the two
  "not covered" lines, image caveat bullet.
- `agents/clustermax/checks/health-checks/4-active-gpu/nvbandwidth.md` (covered, pass
  definition, notes), probe `probes/.../nvbandwidth.sh` (real, executable), suite
  `fleet-observability-regression.yaml`, coverage matrix regenerated (covered 25, gap 17).

Verified:
- ran: `clustermax-coverage.py`, `clustermax-lint.py` (ok 65 check files, 2 suites),
  `clustermax-coverage.py --check`, `test-certified-manifests.sh`: all exit 0.
- ran: `helm template` of the App with `nvbandwidth=true`: six CronJobs, weekly command ends in
  `nvbandwidth`, `gpu-healthcheck-nvbandwidth` suspended, `job-nvbandwidth.yaml` parses.
- read: the image's entrypoint and workdir come from `initial.md`; not pulled or run here.
- inferred: nvbandwidth's output format (a `Running <testcase>.` line, the `memcpy CE` table and
  a `SUM <testcase> <GB/s>` line per testcase) from the upstream README. The wrapper greps the
  testcase names only. If the binary prints them differently, the pass condition is the thing
  to adjust, not the dispatcher.

For the verifier on the sandbox (`engapps-1193-gpu`, one GPU node, driver 570 or newer checked
before the handoff):
- Set `nvbandwidth: "true"` on the StackInstance (or on the App) and re-apply; expect CronJob
  `gpu-healthcheck-nvbandwidth` (suspended) in `monitoring` and `nvbandwidth` at the end of
  `gpu-healthcheck-weekly`'s container command.
- Run once: `kubectl -n monitoring create job --from=cronjob/gpu-healthcheck-nvbandwidth nvbw-now`,
  then `kubectl -n monitoring logs -f job/nvbw-now`. Expect `<node>: starting nvbandwidth as
  job/gpu-healthcheck-nvbandwidth-<node>-<ts> (N GPU(s))` then `<node>: nvbandwidth pass` and
  `done: 0 node check(s) failed`.
- Expect node label `fleet-observability.vcluster.com/healthcheck-nvbandwidth=pass` with the
  `-at` annotation, and ConfigMap `gpu-healthcheck-nvbandwidth-<node>` whose `summary` holds the
  last 40 lines: both `Running host_to_device_memcpy_ce.` and `Running device_to_host_memcpy_ce.`,
  each followed by a `memcpy CE ... bandwidth (GB/s)` table and a `SUM ...` line.
- Failure modes to tell apart: `nvbandwidth not found in image` (exit 2: wrong image), a CUDA
  driver error (driver older than 570: pick an older CUDA tag for `nvbandwidthImage`), or
  `no ..._memcpy_ce result in the output` (binary waived the testcase).
- Probe: `agents/tools/clustermax-run.sh --kubeconfig <cluster> --suite fleet-observability-regression`
  should report `health-checks.4-active-gpu.nvbandwidth` pass with either weekly-run evidence line.

## verifier: nvbandwidth, blocked at apply (2026-11-17)

- Ran: `kubectl diff` of `stacktemplate-gpu-cluster.yaml`, `apps/02-skip-monitoring.yaml` and
  `apps/05-health-checks.yaml` against the sandbox Platform. Server accepts all three; the diff is
  only the nvbandwidth additions.
- Ran: `clustermax-run.sh --suite fleet-observability-regression` on `engapps-1193-gpu`:
  pass=35 fail=1 skip=0. The failure is `health-checks.4-active-gpu.nvbandwidth`
  ("CronJob gpu-healthcheck-nvbandwidth missing"), expected until the App is applied.
- Not done: `kubectl apply` of the three objects (the session's permission mode denied it twice).
  The user applies them, then the remaining steps are: `stack_wait` on
  `engapps-1193-gpu-observability-76f6ed`, run the check once with
  `kubectl -n monitoring create job --from=cronjob/gpu-healthcheck-nvbandwidth nvbw-now`, confirm
  the Job completes, the ConfigMap `gpu-healthcheck-nvbandwidth-<node>` and node label
  `fleet-observability.vcluster.com/healthcheck-nvbandwidth=pass` appear, and the suite reaches 36.
- Inferred, still unverified: nvbandwidth's output contains the two testcase names (the Job's pass
  marker). The first sandbox run settles it.

## verifier: nvbandwidth without a GPU node (2026-11-17, later)

The Shadeform H100 expired and no replacement GPU was available, so this pass covers what
needs no GPU.

- Ran (cluster, no nodes): CronJob `gpu-healthcheck-nvbandwidth` exists in `monitoring`,
  suspended, command `run.sh nvbandwidth`; the weekly command is `dcgm-diag nccl` (switch off);
  the runner ConfigMap carries the job template with the image. Stale node
  `sf-216-81-248-173` deleted.
- Ran (suite): pass=17 fail=19. The nvbandwidth probe passes (object-level). The 19 failures are
  every Prometheus-backed probe, because no pod can run without a node. Not a regression.
- Ran (local docker, no GPU): `ghcr.io/slapshin/nvbw:cuda-12.8.1` pulls (amd64), has
  `/opt/nvbandwidth/nvbandwidth`, not on PATH (the wrapper handles both), links `libnvidia-ml.so.1`
  from the host driver as DCGM and gpu-burn do.
- Read (NVIDIA/nvbandwidth `nvbandwidth.cpp`, `output.cpp`, binary strings): a testcase prints
  `Running <name>.`, the `memcpy CE ...` table and `SUM <name> <GB/s>`; a waived one prints
  `Waived <name>: reason`; a failed run prints `ERROR: ...`; `main` returns 0 in all three cases.
  The author's marker (bare testcase name) would have passed a waived testcase. Fixed: the Job now
  fails on any `^ERROR` line and requires `^SUM <name> ` for both testcases. Check file and README
  wording updated; static tests, lint and coverage check exit 0.
- Not done, needs a GPU node: run the Job once, see the ConfigMap and the node label, suite at 36.
- Needs a Platform apply by the user: the health-checks App on the sandbox still holds the old
  marker; re-apply `apps/05-health-checks.yaml` before the first GPU run.
