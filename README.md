# Agent coding workflow

A template for working with coding agents (mainly Claude Code; `AGENTS.md` also works for
Codex and others) in a systematic way. The human defines, reviews and runs; the agent writes.

**Principle:** human effort goes into the agent's environment (context, automated
verification) and into review, not into the conversation. Every piece solves a concrete
problem; if one doesn't help in a given project, don't use it.

## Installing into a project

```bash
git clone https://github.com/<your-user>/<this-repo>.git ~/agent-workflow
~/agent-workflow/install.sh /path/to/project
```

It never overwrites existing files. Requires the GitHub CLI (`gh auth login`) for `/pr` and
`/review`. Then:
1. Fill in `scripts/check.sh` and `scripts/format.sh` with your stack's commands.
2. Adapt `AGENTS.md` (or ask the agent to convert your existing one to this format).
3. Delete the CI you don't use (`.github/workflows/check.yml` or `.gitlab-ci.yml`).

## What's included

| File | Purpose |
|---|---|
| `AGENTS.md` | Short index (<100 lines): map, commands, links to docs, Definition of Done, lessons learned. |
| `CLAUDE.md` | Just imports `AGENTS.md` so Claude Code reads it. |
| `docs/` | Source of truth: `glossary.md`, `architecture.md`, `specs/`, `decisions/` (ADRs). |
| `scripts/check.sh` | Full verification (tests + typecheck + lint). Used by the hook, CI and you. |
| `scripts/format.sh` | Formats one file. Used by the hook after every edit. |
| `.claude/settings.json` | Hooks, permission allow/deny lists, and plan mode as the default mode. |
| `.claude/hooks/verify.sh` | `Stop` hook: if `check.sh` fails, the agent can't call the task done (max 3 attempts). |
| `.claude/hooks/format.sh` | `PostToolUse` hook: formats every file the agent edits. |
| `.claude/agents/reviewer.md` | Reviewer subagent, read-only, clean context. |
| `.claude/commands/review.md` | `/review [base-branch]` → runs the reviewer on the branch, with the issue it implements as context. |
| `.claude/commands/pr.md` | `/pr` → checks the Definition of Done, proposes title/body, then commits, pushes and opens the PR (`Closes #<n>`). |
| `.claude/commands/docs-sync.md` | `/docs-sync` → finds docs that are out of date with the code. |
| CI (`check.yml` / `.gitlab-ci.yml`) | Final gate: runs `check.sh` on every PR/MR. |

## Lifecycle of a task

**One issue = one session = one PR.** No task files, no plan files, no agent memory between
sessions: the issue says what to do, the PR records what was done and why. If a task doesn't
fit in one session, the issue is too big: split it into several issues.

1. **Define** — a GitHub issue: what, why, acceptance criteria.
2. **Start** — one session per issue, in its own worktree (`git worktree add ../<proj>-<n>
   -b <n>-<slug>`), so several issues can run in parallel. Tell it: "work on #<n>".
3. **Plan** — every session starts in plan mode (`defaultMode: "plan"`), so the agent can't
   edit anything yet. It reads the issue, explores and proposes a plan with a **risk level**.
   If it doesn't fit in one session, it proposes how to split the issue.
4. **Implement** — approve the plan choosing to continue in **auto mode** (Claude Code
   v2.1.83+). The format hook formats each file; the `Stop` hook won't let the agent stop
   while `check.sh` fails; the `deny` list still applies.
5. **Review** — according to risk (table below). Read **the tests first**.
6. **PR** — `/pr`: Definition of Done check, PR with `Closes #<n>`. A human always merges.
7. **Improve the harness** — for every correction you make in review: is it a harness gap?

### Review by risk

| Risk | Examples | Review |
|---|---|---|
| Low | config, copy, local refactors covered by tests | Green CI + quick look at the diff |
| Medium | business logic, internal APIs | `/review` + read the diff and tests |
| High | auth, payments, data, migrations, public APIs | `/review` (ideally also another tool/model) + full human review + security |

Require evidence before reviewing: purpose, `check.sh` output, what was ruled out and why.

## Rules of the method

- **AGENTS.md is an index.** If something takes more than 2-3 lines, it goes in `docs/` and gets linked.
- **Gates over instructions.** Anything a machine can check goes into a hook / linter /
  test / CI, not into `AGENTS.md`.
- **If you correct the same thing twice, automate it.** If you can't, add one line to
  "Lessons learned".
- **One issue = one session = one PR.** If it doesn't fit in a session, split the issue.
  No task or plan files: the "what" is in the issue, the changes in git, the "why" in the PR.
- **The reviewer is not the author.** Clean context and, for critical code, a different tool or model.
- **Doc maintenance.** Run `/docs-sync` periodically (e.g. weekly or before each release).
- **Only add pieces for real pain.** No extra hooks or docs "just in case".

## Recommended gradual adoption

When starting from scratch, you don't need to switch everything on day one:
1. `AGENTS.md` + `scripts/check.sh` + `Stop` hook + CI.
2. Format hook and permission allowlist, once approving commands or formatting become annoying.
3. `/pr`, once writing PR descriptions by hand gets tedious.
4. `/review`, once review becomes your bottleneck.
5. `/docs-sync`, once `docs/` starts growing.

