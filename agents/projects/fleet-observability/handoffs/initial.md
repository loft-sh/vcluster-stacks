# Initial handoff (2026-11-17)

Goal: Fleet Observability as a Stack with ClusterMAX coverage, Linear P-ENGAPPS-1505, issue
ENGAPPS-1193, branch `engapps-1193`. Read `PROJECT.md` first.

Known:
- Stack at `certified-stacks/fleet-observability`; static tests green; NVSentinel fully removed
  (user decision 2026-11-17).
- Sandbox: Platform 5.0.0-rc.7 on GKE, cluster `engapps-1193-gpu` in project `default`, one
  Shadeform H100 private node. Host Stack and GPU Stack Healthy. Details in the session memory,
  not in the repo.
- Coverage matrix: `agents/clustermax/coverage/fleet-observability.md`. Gaps map to issues
  ENGAPPS-1155, 1158, 1161, 1162, 1163, 1223, 1224.

Done looks like: a gap issue picked up moves its check rows from gap to covered, with a real
probe, static tests green, regression suite green on the sandbox, README updated.
