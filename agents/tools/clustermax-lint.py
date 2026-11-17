#!/usr/bin/env python3
"""Lint every ClusterMAX check file: frontmatter shape, id matches path, probe exists and is
executable (or is "manual"), statuses use the vocabulary. Exit 1 on any error."""
import os, re, sys
from pathlib import Path
import yaml

AGENTS = Path(__file__).resolve().parent.parent
CM = AGENTS / "clustermax"
STATUSES = {"covered", "partial", "gap", "out-of-scope", "unknown"}
errors = []

def frontmatter(path):
    text = path.read_text()
    m = re.match(r"---\n(.*?)\n---\n", text, re.S)
    if not m:
        errors.append(f"{path}: no frontmatter"); return None
    try:
        return yaml.safe_load(m.group(1))
    except yaml.YAMLError as e:
        errors.append(f"{path}: frontmatter does not parse: {e}"); return None

checks = sorted((CM / "checks").rglob("*.md"))
ids = set()
for p in checks:
    fm = frontmatter(p)
    if fm is None: continue
    rel = p.relative_to(CM / "checks")
    want = ".".join(rel.with_suffix("").parts)
    cid = fm.get("id")
    if cid != want:
        errors.append(f"{rel}: id {cid!r} must equal path-derived {want!r}")
    if cid in ids: errors.append(f"{rel}: duplicate id {cid}")
    ids.add(cid)
    cm = fm.get("clustermax") or {}
    for k in ("version", "page", "section", "item"):
        if not cm.get(k): errors.append(f"{rel}: clustermax.{k} missing")
    if "evaluator_check" not in cm: errors.append(f"{rel}: clustermax.evaluator_check missing (may be empty)")
    if not isinstance(fm.get("criteria"), list): errors.append(f"{rel}: criteria must be a list")
    probe = fm.get("probe")
    if probe != "manual":
        pp = CM / str(probe)
        if not pp.is_file(): errors.append(f"{rel}: probe {probe} not found")
        elif not os.access(pp, os.X_OK): errors.append(f"{rel}: probe {probe} is not executable")
    cov = fm.get("coverage") or {}
    if not cov: errors.append(f"{rel}: coverage has no stacks")
    for stack, row in cov.items():
        st = (row or {}).get("status")
        if st not in STATUSES: errors.append(f"{rel}: coverage.{stack}.status {st!r} not in {sorted(STATUSES)}")
        if st in ("covered", "partial") and not (row or {}).get("where"):
            errors.append(f"{rel}: coverage.{stack} is {st} but 'where' is empty")
        if st == "gap" and probe != "manual" and (row or {}).get("issue") == "" and "No owner" not in p.read_text() and "no owner" not in p.read_text():
            errors.append(f"{rel}: gap without an issue; link one or write 'No owner' in Notes")
        if st == "out-of-scope" and probe != "manual":
            errors.append(f"{rel}: out-of-scope checks use probe: manual")

for s in sorted((CM / "suites").glob("*.yaml")):
    suite = yaml.safe_load(s.read_text()) or {}
    for cid in suite.get("checks") or []:
        if cid not in ids: errors.append(f"suites/{s.name}: unknown check id {cid}")

if errors:
    print("\n".join("FAIL " + e for e in errors), file=sys.stderr); sys.exit(1)
print(f"ok {len(checks)} check files, {len(list((CM / 'suites').glob('*.yaml')))} suites")
