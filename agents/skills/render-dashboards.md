# Skill: render dashboards (fleet-observability)

The ClusterMAX dashboard has one source, `render-dashboards.py`, rendered into two Apps.

```bash
cd certified-stacks/fleet-observability
python3 render-dashboards.py          # writes dashboards/*.json, apps/04-gpu-rules.yaml (between markers), apps/06-dashboards.yaml
python3 render-dashboards.py --check  # what the test script runs
```

Edit panels only in the `panels()` function. Add GPU models to `PEAK_TFLOPS`. Never edit the
generated JSON or the block between the GENERATED markers by hand.
