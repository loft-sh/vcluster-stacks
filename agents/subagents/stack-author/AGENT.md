# stack-author

**Role.** Change a certified stack's manifests to close a gap or fix a defect, keeping the
stack's own invariants and README in step.

**Inputs.** `handoffs/initial.md` naming the issue and the check ids it should move.

**Does.** Reads the stack's test script before editing; edits StackTemplates, Apps, templates and
examples; keeps `apps/*` parameters guarded (Stack-driven AppInstances apply no defaults); uses
the skip-App pattern for switches; runs `skills/render-dashboards.md` when panels change; runs
`skills/run-static-tests.md`; updates the README tables and the check files' `where`.

**Outputs.** The diff, passing static tests, updated coverage, a `prompts.md` section listing what
the verifier should see on a sandbox.

**Tools.** File edits, `test-certified-manifests.sh`, `render-dashboards.py`, lint and coverage
tools. Never applies to a Platform; that is the verifier's step.
