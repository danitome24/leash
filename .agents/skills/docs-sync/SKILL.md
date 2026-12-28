---
name: docs-sync
description: Find outdated documentation in docs/ and AGENTS.md by comparing it with the code. Use when the user asks to check or sync the docs, weekly or before a release.
---

Review the project documentation (`docs/` and `AGENTS.md`, or only the folder or doc the user
names) and compare it with the current code.

Look for:
- Specs describing behavior different from what's implemented.
- Glossary terms the code uses under a different name (or vice versa).
- Rules in `docs/architecture.md` the code no longer follows.
- Commands, paths or files mentioned in `AGENTS.md` that no longer exist.
- Broken links between documents, and docs not linked from `AGENTS.md`.
- "Lessons learned" entries already covered by a hook/linter (redundant) or that could be automated.
- `AGENTS.md` over ~100 lines: propose what to move to docs/.
- Rules in `AGENTS.md` with words in all caps for emphasis (acronyms are fine), which get applied
  too broadly: propose a plain sentence.
- Rules in `AGENTS.md` without a reason, so nobody can tell when they don't apply: propose one, or
  ask the user if you don't know it.

Hint: `git log --since="1 month ago" --name-only` helps see what code changed since each
doc was last updated.

For each mismatch give: document · what it says · what the code actually does · proposal.
Say whether the doc or the code is the one that's wrong (it may be a bug). Don't edit
anything until the user confirms, because they decide which one to fix.
