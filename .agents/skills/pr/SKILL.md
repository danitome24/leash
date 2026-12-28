---
name: pr
description: Commit, push and open the pull request for the issue this branch implements. Use only when the user asks to open the PR or ship the work.
disable-model-invocation: true
---

Open the pull request for the current branch. If the user gave extra notes for the PR, include
them in the body.

1. Get the current state: run `git branch --show-current` and `git status --short`.
2. The issue is the number the branch name starts with (`<n>-<slug>`). Read it with
   `gh issue view <n>`. If the branch has no number, ask the user which issue it is (or none).
3. Check the Definition of Done in `AGENTS.md`. If something is missing, tell the user and stop.
4. Propose: 3 PR titles (Conventional Commits, different types) and the PR body:
   - what was done and why, what was ruled out and why;
   - how to test it, the risk level, and a `bash scripts/check.sh` summary;
   - `Closes #<n>`, plus the user's notes, if any.
   Also propose, if any: an ADR in `docs/decisions/` for a structural decision, or one line
   for "Lessons learned" in `AGENTS.md` (better: a check that automates it).
5. Wait for the user's choice. Then commit, push and `gh pr create`. Never merge: the user
   does that, because a human has to approve what reaches the base branch.
