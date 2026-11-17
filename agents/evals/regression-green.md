# Eval: regression suite is green

```bash
agents/tools/clustermax-run.sh --kubeconfig <cluster> --suite <stack>-regression \
  --report agents/projects/<project>/reports/$(date -u +%Y%m%dT%H%M%SZ).md
```

Exit 0. Skips are allowed only for checks whose probe is a stub or whose hardware is absent
(for example NVLink on PCIe GPUs), and the report says which.
