# Leash

**Put your coding agent on a leash.** Let it run on its own, and let your project's checks
decide when the work is done.

Leash is a drop-in workflow for **Claude Code, Codex and GitHub Copilot**. You decide what to
build and you review it; the agent plans, writes the code and opens the PR. In between,
automated gates keep it honest: the agent can't call a task done while your tests, typecheck or
lint are failing.

> Spend your effort on the agent's environment and on review, not on babysitting the chat.

## Why Leash

- **Agents say "done" when it isn't.** Leash runs your full check every time the agent
  tries to stop. If it fails, the agent gets the error and keeps going.
- **Long chats lose the thread.** Leash makes every task one issue, one session and one PR.
  The issue says what to do, git records the change, and the PR explains why.
- **Prompts get ignored. Gates don't.** Anything a machine can check goes in a hook, a linter
  or CI, not in a wall of instructions.
- **Review is the bottleneck.** Every plan comes with a risk level, and that level decides
  how much review the change gets. A reviewer subagent with a clean context gives you a
  second opinion.

## Quick start

From your project's folder (new or existing), pick your agents:

```bash
curl -fsSL https://raw.githubusercontent.com/danitome24/leash/main/install.sh | bash -s -- --agent claude
```

`--agent` takes `claude`, `codex`, `copilot` or several of them (`--agent claude,codex`).
Other options: `--ci github|gitlab|none` (detected from your git remote by default) and
`--dir PATH`. It always installs the latest Leash from `main`.

The installer never overwrites anything. If a file already exists, it leaves it alone and
tells you. If your agent's config file already exists (`.claude/settings.json`,
`.codex/hooks.json`, `.codex/config.toml`), Leash's version is written next to it as
`*.leash.*` and you merge it, or ask your agent to. **The Stop gate isn't active until you do.**

Then make it yours (about 10 minutes):

1. **Tell it how to verify your project.** Put your test, typecheck and lint commands in
   `scripts/check.sh` and your formatter in `scripts/format.sh`. Examples for Node, Python
   and Go are already in there.
2. **Describe your project.** Fill in `AGENTS.md`: what the project is, the repo map, the
   commands. Already have one? Ask the agent to convert it to this format.
3. **Sign in to the GitHub CLI** (`gh auth login`). The `pr` and `review` skills use it.
4. **Codex only:** open Codex in the project, trust it, and approve the Leash hooks with
   `/hooks`. Codex ignores `.codex/` until you do.

**Requirements:** `bash`, `git`, `curl` and `gh`. Claude Code v2.1.83+ (for auto mode).

Leash doesn't update itself: once installed, every file is yours.

## How you work with it

```
Issue  →  Plan  →  Implement  →  Review  →  PR  →  You merge
          (plan mode)  (gated)    (by risk)
```

1. **Write an issue.** What, why and acceptance criteria.
2. **Start a session for it**, ideally in its own worktree so several issues can run in
   parallel. With Claude Code:
   ```bash
   claude --worktree 42-login-oauth
   ```
   With other agents, create the worktree yourself with
   `git worktree add ../myproject-42 -b 42-login-oauth` and start it there. Then tell the
   agent: *"work on #42"*.
3. **Approve the plan.** Start in plan mode (Claude Code does by default; in Codex and Copilot
   use `/plan`), so the agent can't edit anything yet. It reads the issue and the docs and
   proposes a plan with a **risk level**. If the work is too big for one session, it proposes
   how to split the issue.
4. **Let it run.** When the agent tries to stop, the changed files get formatted and
   `scripts/check.sh` runs. While it fails, the agent can't stop (after 3 failed attempts it
   stops and hands control back to you). Dangerous commands stay blocked.
5. **Review by risk** (see below). Read the tests first.
6. **Ship it with the `pr` skill.** It checks the Definition of Done, suggests a title and
   body and opens the PR with `Closes #42`. A human always merges.

### Skills

| Skill | What it does |
|---|---|
| `review` | A reviewer subagent with a clean context reviews the branch against its issue. You see its report, plus the agent's opinion on each finding. |
| `pr` | Checks the Definition of Done, proposes the PR, then commits, pushes and opens it. Only runs when you ask for it. |
| `docs-sync` | Finds docs that no longer match the code. Run it weekly or before a release. |

Call them as `/review` in Claude Code and Copilot, or `$review` in Codex.

### Review by risk

| Risk | Examples | Review |
|---|---|---|
| Low | config, copy, local refactors covered by tests | Green CI and a quick look at the diff |
| Medium | business logic, internal APIs | `review`, then read the diff and the tests |
| High | auth, payments, data, migrations, public APIs | `review` (ideally another model too), a full human review and a security pass |

## What gets installed

| | Common | Claude Code | GitHub Copilot | Codex |
|---|---|---|---|---|
| Instructions | `AGENTS.md` | `CLAUDE.md` → `@AGENTS.md` | reads `AGENTS.md` | reads `AGENTS.md` |
| Skills | `.agents/skills/` | one symlink per skill in `.claude/skills/` | reads `.agents/skills/` | reads `.agents/skills/` |
| Reviewer | `.agents/agents/reviewer.md` | `.claude/agents/reviewer.md` | `.github/agents/reviewer.agent.md` | `.codex/agents/reviewer.toml` |
| Stop gate | `.leash/hooks/verify.sh` | `.claude/settings.json` | `.github/hooks/leash.json` | `.codex/hooks.json` |
| Blocked commands | | `permissions.deny` | `.leash/hooks/guard.sh` | `.codex/rules/leash.rules` |
| Verification | `scripts/check.sh`, `scripts/format.sh`, CI | | | |

The reviewer files for each agent are generated from `.agents/agents/reviewer.md` when you
install. If you change the source later, copy the change to them (or delete them and run the
installer again).

## The rules

- **`AGENTS.md` is an index, not an encyclopedia.** Keep it under 100 lines. Anything longer
  than 2-3 lines goes in `docs/` and gets linked.
- **Gates over instructions.** If a machine can check it, automate it.
- **Correct the same thing twice? Automate it.** If you can't, add one line to "Lessons
  learned" in `AGENTS.md`.
- **One issue = one session = one PR.** No task files or plan files, and no agent memory
  between sessions.
- **The reviewer is not the author.** It reviews with a clean context, and for critical code
  with a different tool or model.
- **Add pieces only for real pain.** No extra hooks or docs "just in case".

## Adopt it gradually

You don't need everything on day one:

1. `AGENTS.md`, `scripts/check.sh`, the Stop gate and CI. This is the core.
2. The formatter and the blocked commands, once fixing formatting or approving commands gets
   annoying.
3. `pr`, once writing PR descriptions gets tedious.
4. `review`, once review becomes your bottleneck.
5. `docs-sync`, once `docs/` starts growing.

## Developing Leash

```
.agents/      skills and the reviewer source (installed as is)
.leash/hooks/ verify.sh and guard.sh (installed as is)
adapters/     per-agent config: claude/, copilot/, codex/
template/     project files copied once: AGENTS.md, scripts/, docs/, ci/
install.sh    the installer
site/         the landing page (deployed to GitHub Pages)
tests/        bash tests/install.test.sh
```

## License

[MIT](LICENSE)
