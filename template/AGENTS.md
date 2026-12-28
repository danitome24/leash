# AGENTS.md

<!--
This file is an index, not an encyclopedia. Target: < 100 lines.
- Only write what the agent can't see in the code. Folder maps go stale, and it can list files.
- Write rules as plain sentences with their reason, so the agent knows when one doesn't apply.
- If something needs more than 2-3 lines, it goes in docs/ and is only linked here.
- If something can be checked by a machine (formatting, lint, imports...), it goes in a
  hook/linter/CI, not here.
-->

## What this project is
<!-- 2-3 lines: what it does, who it's for, main stack -->
[Name] is ... Stack: ...

## Commands
- Install: `...`
- Full verification (tests + typecheck + lint): `bash scripts/check.sh`
- Single tests: `...`
- Run locally: `...`

## Documentation
`docs/` is the source of truth. Read what's relevant before planning, so the plan fits it.
- `docs/glossary.md` — domain terminology. Use these exact terms, so code, docs and PRs match.
- `docs/architecture.md` — layers, allowed dependencies, key decisions.
- `docs/specs/` — functional specifications per module.
- `docs/decisions/` — design decisions (ADRs). Check before changing anything structural:
  the option you prefer may already have been ruled out.
<!-- add each new doc here with one line on when to read it -->

## How we work
- One GitHub issue = one session = one PR, so each change can be reviewed and reverted on its own.
  The issue (`gh issue view <n>`) says what to build and when it's done.
- Branch names are `<n>-<short-slug>` (e.g. `42-login-oauth`), because the `review` and `pr`
  skills read the issue number from them.
- Before you edit, explore the code and the relevant docs, then write a short plan with a risk
  level (low / medium / high), because the risk decides how much review the change gets.
- If the plan doesn't fit in one session, propose how to split the issue instead of starting:
  long sessions lose context and big PRs are hard to review.
- Before you implement, draft the acceptance tests with the `acceptance-tests` skill and stop until
  the user approves them, so you both agree on what done means. Skip it if behavior doesn't change.
- Verify as you go, so a failure points to the last thing you changed.
- If a decision contradicts docs/ or isn't covered by them, stop and ask: the user may know
  something the docs don't say.
- Finish with the `pr` skill, which checks the Definition of Done.

## Definition of Done
A task is done when all of this is true:
- [ ] New or updated tests cover the change
- [ ] `bash scripts/check.sh` passes (paste a summary of the output)
- [ ] If behavior changes, the corresponding doc in docs/ is updated
- [ ] Final summary: what was done, what was ruled out and why, what's left

## Rules that can't be checked automatically
<!-- Only judgment/intent. If a rule can be automated, move it to a hook/linter. -->
- Only a human edits `tests/acceptance/` (you are blocked from it), because those tests define when
  the issue is done. If one looks wrong, propose the fix with the `acceptance-tests` skill.
- Don't modify other existing tests to make them pass, because they describe behavior someone
  relies on. If one looks wrong, say so and ask.
- Mention new dependencies in the plan, because each one is code the user has to trust and update.
- Only a human edits `scripts/check.sh`, because it decides when your work is done. If it needs a
  change, propose the exact lines.
- [Rule], because [reason].

## Lessons learned
<!-- Repeated agent mistakes. One line each. Review periodically:
     if something here can be automated, move it to a hook/linter and delete it. -->
- ...
