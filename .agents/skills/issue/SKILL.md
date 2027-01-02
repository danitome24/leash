---
name: issue
description: Work on a GitHub issue from start to a change that is ready for review and a PR - branch, plan with a risk level, implementation, docs and summary. Use when the user asks to work on, start, implement or fix an issue (e.g. "work on #42").
---

Take one issue to a change the user can review and ship. What follows is what each part has to
achieve and why. Choose your own steps and scale them to the issue: a typo doesn't need the same
exploration as a migration. The plan is the exception: even for a typo, send it as a message
before the first edit, because it's the user's only chance to correct you before there is a diff.

If `docs/workflow.md` exists, read it first. It holds this project's own steps, such as checking
the UI in a browser. They add to this skill, and where the two differ the project's file wins,
because its authors know the project.

## Understand the issue
- Read it with `gh issue view <n>`, and its discussion with `gh issue view <n> --comments`, because
  decisions often end up there. If the user gave no number, ask which issue it is.
- Know what "done" means before you start. If the issue has no acceptance criteria or they can be
  read in two ways, propose your reading and ask, because the review is done against them.
- Work on a branch with the name format in `AGENTS.md`, created from an up-to-date base branch, so
  the diff only has this issue's changes. If the issue already has a branch, continue on it.
  If a worktree tool gave your new branch another name, rename it instead of creating a second one.
- If there are uncommitted changes you didn't make, ask what to do with them: they may be someone's
  unfinished work, and they would end up in this PR.

## Plan
- Explore the code the change touches and the docs that cover it, so the plan reuses what exists
  and fits decisions already made.
- The plan says what changes and where, how you will check each acceptance criterion, and the risk
  level. Two lines are enough for a small issue. Send it and keep going, unless you have a question
  or the user asked to approve the plan first.
- Set the risk by what breaks if the change is wrong, because it decides how much review it gets:
  low (config, copy, refactors covered by tests), medium (business logic, internal APIs) or high
  (auth, payments, data, migrations, public APIs). If it turns out higher than planned, say so.
- If the docs don't cover a decision that is hard to undo or that users will notice, ask, with the
  options and the one you'd choose. The same goes for a decision that contradicts them. Settle
  smaller ones yourself and mention them in the summary.
- If the work doesn't fit in one session, propose how to split the issue instead of starting,
  because long sessions lose context and big PRs are hard to review.

## Make the change
- Stay within the issue, so the PR can be reviewed and reverted on its own. Report other problems
  you find instead of fixing them.
- Check each piece as you finish it, with the narrowest test that covers it, so a failure points to
  the last thing you changed.
- If what you learn breaks the plan, tell the user what changed and why before you go on, because
  they are expecting the plan they saw.

## Keep the docs true
The next session only knows what is written down. If the change alters a rule, a decision or a
term, update the doc that holds it in the same branch: for example `docs/architecture.md`, a new
ADR in `docs/decisions/` or `docs/glossary.md`. If nothing changed, leave the docs alone.

## Hand over
- Go through the Definition of Done in `AGENTS.md` and the issue's acceptance criteria one by one.
- In the summary, say what changed, the risk level and what you didn't check, with the reason. The
  user decides where to look from this, so an unchecked point they don't know about is worse than
  one you admit.
- Suggest the next step and leave it to the user: the `review` skill if the risk is medium or high,
  then the `pr` skill. Don't commit, push or open the PR from here, because `pr` does that once the
  user has chosen to ship.
