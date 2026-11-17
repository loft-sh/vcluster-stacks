# Eval: static tests

Every stack touched by the change passes its own test script.

```bash
./certified-stacks/<stack>/test-certified-manifests.sh   # exit 0
```

For fleet-observability this also proves the dashboards match `render-dashboards.py` and every
App renders through Helm with the values the Stacks pass.
