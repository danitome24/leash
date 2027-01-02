---
name: docs-sync
description: Find outdated documentation in docs/ and AGENTS.md by comparing it with the code. Use when the user asks to check or sync the docs, weekly or before a release, and when the agent's model or Claude Code changes.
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

## When the model or the agent changes

Do this part only when the user says the agent's model or version changed, or asks for it.
Instructions written for an older model become noise or get over-applied, and old approvals
keep skipping the prompts and checks that would catch a mistake today.

**Instructions**
- Claude Code: ask the user to type `/doctor prompt-audit` (v2.1.283 or later). It reports
  outdated or conflicting instructions in `AGENTS.md`, `CLAUDE.md` and the skills, and changes
  nothing until they ask.
- Codex and Copilot, or an older Claude Code: do it yourself. Read `AGENTS.md` and
  `.agents/skills/`, and flag instructions that work around a limit the current model no longer
  has, or that contradict each other.

**Saved approvals**
- Claude Code: read `.claude/settings.local.json` in the main checkout (the first path in
  `git worktree list`), because "Yes, and don't ask again" saves its allow rules there, even from
  a worktree. A command that matches a narrow allow rule runs without the auto mode classifier
  seeing it. List the rules that are too broad, that the project no longer uses, or that were for
  a one-off task, each with a reason to remove it. Leash blocks you from editing that file, so
  the user removes them, in `/permissions` or in an editor.
- Claude Code: run `claude auto-mode critique` and summarize the result. It only reviews custom
  `autoMode` rules, not allow rules. If it finds no custom rules, there is nothing to do.
- Codex: do the same review with the allow rules in `~/.codex/rules/default.rules`.
- Copilot CLI: do the same with this project's entries in `~/.copilot/permissions-config.json`.
- The Codex and Copilot files are the user's own, outside the project. Propose the removals and
  let the user make them.
