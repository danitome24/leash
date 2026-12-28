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
`--dir PATH`. It always installs the latest Leash from `main`. If your team doesn't want Leash,
add `--personal` to [install it only for you](#personal-mode).

The installer never overwrites anything. If a file already exists, it leaves it alone and
tells you. If your agent's config file already exists (`.claude/settings.json`,
`.codex/hooks.json`, `.codex/config.toml`), Leash's version is written next to it as
`*.leash.*` and you merge it, or ask your agent to. **The Stop gate isn't active until you do.**
Once it is, the agent can't edit those files, so later merges are yours to do.

Then make it yours (about 10 minutes):

1. **Tell it how to verify your project.** Open `scripts/check.sh` in your editor and put your
   test, typecheck and lint commands in it. Do it yourself: the agent
   [can't edit this file](#changing-the-gate). Your formatter goes in `scripts/format.sh`.
   Examples for Node, Python and Go are already in both. **Until you do this, the check fails
   on purpose:** the Stop gate blocks the agent and CI is red, because nothing is being verified.
2. **Describe your project.** Fill in `AGENTS.md`: what the project is, the repo map, the
   commands. Already have one? Ask the agent to convert it to this format.
3. **Sign in to the GitHub CLI** (`gh auth login`). The `pr` and `review` skills use it.
4. **Codex only:** open Codex in the project, trust it, and approve the Leash hooks with
   `/hooks`. Codex ignores `.codex/` until you do.

**Requirements:** `bash`, `git`, `curl` and `gh`. Claude Code v2.1.283+ (it
starts in [auto mode](#auto-mode)). Older versions work too.

Leash doesn't update itself: once installed, every file is yours.

## Personal mode

Use Leash in a project without installing it for the whole team:

```bash
curl -fsSL https://raw.githubusercontent.com/danitome24/leash/main/install.sh | bash -s -- --agent claude --personal
```

Nothing shows up in `git status`: what goes inside the repo is hidden with `.git/info/exclude`,
and your project's `.gitignore` doesn't change. Then put your commands in `.leash/check.sh`
yourself. As in a normal install, it fails until you do and the agent can't edit it.

| | Where it goes |
|---|---|
| Verification | `.leash/check.sh` and `.leash/format.sh`. If the project has its own `scripts/check.sh` or `scripts/format.sh`, the gate runs that one instead |
| Instructions | An existing `AGENTS.md` is left as it is. Without one, they go in `CLAUDE.local.md` (only Claude Code reads it) |
| Claude Code | Gate and blocked commands in `.claude/settings.local.json`. Skills and reviewer in `~/.claude/` |
| Codex | Hooks and reviewer in `~/.codex/`, skills in `~/.agents/skills/`. `config.toml` and `leash.rules` in the repo's `.codex/` |
| GitHub Copilot | Hooks and reviewer in `~/.copilot/`, skills in `~/.agents/skills/` |

The Codex and Copilot hooks in your home folder do nothing in projects without a personal Leash.
The skills and the reviewer are available in all your projects. If you already have one with the
same name, yours stays and Leash's isn't installed.

**Worktrees:** the gate also works in the ones you create later. Everything stays in the main
checkout, the hooks find it there, and the check runs on the worktree's code. Claude Code needs
v2.1.211+ for this. `CLAUDE.local.md` reaches the worktrees that `claude --worktree` creates; if
you create one somewhere else, copy the file to it.

**Limits:**

- **No CI, and the gate only applies on your machine.** Nothing checks your teammates' changes, or
  yours if you push without the agent.
- **Codex:** at user level, `config.toml` and `leash.rules` would change all your projects, so they
  stay in the main checkout. Don't count on them in other worktrees: there, `guard.sh` blocks the
  same commands, once you approve the hooks with `/hooks`.
- **Codex and Copilot instructions:** neither reads a personal file for a single project. Without an
  `AGENTS.md` they get the gate and the skills, but no project instructions.
- **Windows:** Claude Code doesn't share `.claude/settings.local.json` between worktrees there, so
  the gate only works in the main checkout.

To remove it, delete `.leash/`, `CLAUDE.local.md`, `.claude/settings.local.json` (or only Leash's
part), the two files in `.codex/` and the Leash lines in `.git/info/exclude`. Do this too before
installing Leash for the whole team, or git will keep hiding `.leash/`. What's in your home folder
is shared by all your projects: delete it when no project uses a personal Leash.

## How you work with it

```
Issue  →  Plan  →  Implement  →  Review  →  PR  →  You merge
                       (gated)    (by risk)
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
3. **The agent plans.** It reads the issue and the docs and writes a short plan with a **risk
   level** before it edits. If the work is too big for one session, it proposes how to split the
   issue.
4. **Let it run.** When the agent tries to stop, the changed files get formatted and
   `scripts/check.sh` runs every check and lists the ones that failed. While any fails, the agent
   can't stop (after 3 failed attempts it stops and hands control back to you). Dangerous
   commands stay blocked.
5. **Review by risk** (see below). Read the tests first.
6. **Ship it with the `pr` skill.** It checks the Definition of Done, suggests a title and
   body and opens the PR with `Closes #42`. A human always merges.

### Auto mode

In Claude Code, Leash doesn't set a permission mode. With v2.1.283+, sessions in a terminal or VS
Code start in **auto mode**, where a classifier reviews risky actions instead of asking you, unless
your own settings say otherwise. To switch, press `shift+tab` or start with
`claude --permission-mode auto`.

Optionally, tell the classifier what you trust in your own `~/.claude/settings.json`. Keep
`"$defaults"` in every list, or you lose the built-in rules:

```json
{
  "autoMode": {
    "environment": ["$defaults", "Source control: github.com/your-org and all repos under it"],
    "hard_deny": ["$defaults", "Never force push"]
  }
}
```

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
| [Blocked commands](#blocked-commands) | | `permissions.deny` in `.claude/settings.json` | `.leash/hooks/guard.sh` | `.codex/rules/leash.rules` and `.leash/hooks/guard.sh` |
| Verification | `scripts/check.sh`, `scripts/format.sh`, CI | | | |

The reviewer files for each agent are generated from `.agents/agents/reviewer.md` when you
install. If you change the source later, copy the change to them (or delete them and run the
installer again).

### Blocked commands

The rule of thumb: if the agent gets it wrong once, can you undo it? Bad code can be reverted.
Lost work or a merged PR can't.

| Blocked | Claude Code | GitHub Copilot | Codex |
|---|---|---|---|
| Losing uncommitted work: `git reset --hard`, `git checkout -- …`, `git restore`, `git clean`, `git stash drop`, `rm -rf` / `rm -fr` | yes | yes | yes |
| Merging a PR: `gh pr merge`, `gh api …/merge` | yes | yes | yes |
| Reading `.env` and `.env.*`, in any folder | yes | yes | from the shell and MCP tools |
| Editing the gate: `.leash/hooks/`, `scripts/check.sh` (`.leash/check.sh` in personal mode) and `.claude/settings*.json` | yes | yes, plus `.github/hooks/` and `.codex/` settings | yes, plus `.github/hooks/` and `.codex/` settings |
| Force pushes | only in auto mode, unless you ask for one | yes | yes |

These rules stop mistakes, not a determined bypass. What they can't block:

- **All agents:** they look at the command's text, so a script that does the same thing gets
  through (`python -c "open('scripts/check.sh', 'w')"`, a `make` target that runs `rm -rf`). So
  does a search of a whole folder that happens to include a `.env`.
- **All agents:** the files your check depends on, such as `package.json` scripts or the tests
  themselves. Look at those in the diff.
- **Claude Code:** rules match how a command is usually written. `/bin/rm -rf`, `bash -c "…"` or
  `git -C dir clean` get past them and are left to the permission mode. In the other direction,
  any git command that contains ` --hard` is blocked, even in a commit message.
- **Codex:** rules only match how a command starts, so `gh api …/merge`, `git checkout HEAD -- …`
  and edits to the gate files depend on the `guard.sh` hook. It doesn't run until you trust the
  project and approve it with `/hooks`, and Codex doesn't call it for every tool.
- **GitHub Copilot:** `guard.sh` is the only layer. If it times out, Copilot runs the command.

For a hard limit, use your agent's sandbox, and protect `main` on GitHub so that a PR needs a
human approval.

### Changing the gate

`scripts/check.sh` decides when the agent is done, so only you edit it:

- **The first time:** right after installing, open it in your editor, add one `run <command>` line
  per check, run `bash scripts/check.sh` and commit it. With no `run` line, it always fails.
- **Later:** ask the agent what to change (a new test suite, another linter). It can read and run
  the file, so it can propose the exact lines. You paste them in and commit.

The same goes for `.leash/hooks/` and the agents' settings.

**Keep it fast.** It runs every time the agent tries to stop, and the hook has a 10-minute
timeout. Checks that take over about 2 minutes, such as end-to-end tests, belong in CI: add them
as an extra step in the workflow, not in `scripts/check.sh`.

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
adapters/     per-agent config: claude/, copilot/, codex/; personal.sh adapts it for --personal
template/     project files copied once: AGENTS.md, scripts/, docs/, ci/
install.sh    the installer
site/         the landing page (deployed to GitHub Pages)
tests/        bash tests/install.test.sh
```

## License

[MIT](LICENSE)
