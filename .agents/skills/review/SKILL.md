---
name: review
description: Independent review of the current branch by the reviewer subagent, with a clean context. Use when the user asks to review the work before opening the PR.
---

Get an independent review of this branch's changes against the base branch (`main` unless the
user names another one), including commits and uncommitted changes.

1. Get the current state: run `git branch --show-current`, `git status --short` and
   `git diff --stat $(git merge-base HEAD <base>)`.
2. Launch the **reviewer** subagent. If there is no subagent named `reviewer`, launch a generic
   subagent with the instructions in `.agents/agents/reviewer.md`.
3. Give it as context:
   - The issue it implements: the number the branch name starts with (`<n>-<slug>`).
     Read it with `gh issue view <n>`. If the branch has no number, ask the user
     which issue it is (or none). Without an issue, pass what the user asked for, in their words.
   - The risk level from the plan.
   - Don't pass it your reasoning or justifications, because it has to judge the code on its own.

When it finishes:
1. Show the user its report as is.
2. Say which findings you think are correct and which aren't, and why.
3. Don't apply any changes until the user confirms, because some findings may be wrong.
