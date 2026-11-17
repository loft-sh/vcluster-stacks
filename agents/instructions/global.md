# Global instructions

Every agent in this folder follows these rules, in addition to its own AGENT.md.

1. **Linear is the source of truth.** Scope, out-of-scope lists and issue state come from the
   Linear project. The local `PROJECT.md` and `issues/` are a working copy. When they disagree,
   Linear wins, and the local copy gets updated, not the other way round, unless a human says so.
   Anything the Linear project lists under "Explicitly out of scope" is removed from the stack
   entirely; do not keep a reduced form of it.
2. **Never open a pull request, never publish or post outward** (Linear comments, Slack, docs
   sites, gists) without an explicit yes from the human for that specific action. Drafts go into
   `handoffs/` or the issue file.
3. **Terminology in prose.** "cluster" (not virtual cluster, not tenant cluster), "control plane
   cluster" (not host cluster), "vCluster Platform", "vCluster Labs". Code, CLI flags and API
   field names stay as they are. No em dashes.
4. **Read before write.** Understand the stack's existing patterns (`test-certified-manifests.sh`
   invariants, the skip-App switch pattern, generated dashboards) before changing manifests.
5. **Tests are not optional.** A stack change is done when its static tests exit 0, the
   coverage matrix is regenerated, and the regression suite is green on a sandbox.
6. **Label claims.** Say whether something was read, ran, or inferred. A probe that skipped is
   not a pass.
7. **Sandbox state is not repo state.** Applying manifests to a Platform is a separate,
   announced step (`skills/apply-stack-to-platform.md`). Leftovers after a prune are reported,
   not silently deleted.
