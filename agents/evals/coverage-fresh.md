# Eval: coverage matrix is fresh

```bash
python3 agents/tools/clustermax-lint.py          # exit 0
python3 agents/tools/clustermax-coverage.py --check   # exit 0
```

A change that adds or alters a check file must regenerate `clustermax/coverage/<stack>.md`.
