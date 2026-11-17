# Handoffs between agents

Agents share no conversation history. They pass work as markdown in
`projects/<name>/handoffs/`.

- `initial.md`: written by whoever starts a piece of work. Goal, the Linear issue, what is
  already known (paths, decisions, constraints), what done looks like.
- `prompts.md`: one section per step, appended by each agent when it finishes: what it did, what
  it verified (ran, read, inferred), what the next agent needs. Keep each section under a screen.
- A handoff names files by path and checks by id. It never pastes whole files.

Order of work for a stack change: `requirement-intake` (if a new ClusterMAX item or ticket)
-> `stack-author` -> `verifier` -> `clustermax-auditor` -> `docs-writer` -> `linear-sync`.
