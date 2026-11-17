# Skill: sync with Linear

Direction is always Linear -> local for scope and status, local -> Linear only as drafts a human
posts or approves.

1. Pull: read the project (description, milestones) and its issues; compare with
   `projects/<p>/PROJECT.md` and `issues/*.md`. Update the local files; note what changed in
   `handoffs/prompts.md`.
2. Push (draft): for findings that belong in Linear (new gap, issue done, scope note), write the
   exact text under `handoffs/linear-drafts.md` with the target issue id. Stop there. Posting is
   a human's or an explicitly authorized step.
3. Never change an issue's state, assignee or labels from here.
