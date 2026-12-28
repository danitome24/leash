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
Once it is, the agent can't edit those files, so later merges are yours to do.

Then make it yours (about 10 minutes):

1. **Tell it how to verify your project.** Open `scripts/check.sh` in your editor and put your
   test, typecheck and lint commands in it. Do it yourself: the agent
   [can't edit this file](#changing-the-gate). Your formatter goes in `scripts/format.sh`.
   Examples for Node, Python and Go are already in both. **Until you do this, the check fails
   on purpose:** the Stop gate blocks the agent and CI is red, because nothing is being verified.
2. **Describe your project.** Fill in `AGENTS.md`: what the project is, the commands and what
   the agent can't see in the code. Already have one? Ask the agent to convert it to this format.
3. **Sign in to the GitHub CLI** (`gh auth login`). The `pr` and `review` skills use it.
4. **Codex only:** open Codex in the project, trust it, and approve the Leash hooks with
   `/hooks`. Codex ignores `.codex/` until you do.

**Requirements:** `bash`, `git`, `curl` and `gh`. Claude Code v2.1.283+ (it
starts in [auto mode](#auto-mode)). Older versions work too.

Leash doesn't update itself: once installed, every file is yours.

## How you work with it

```
Issue  →  Plan  →  Acceptance tests  →  Implement  →  Review  →  PR  →  You merge
                   (you approve them)   (gated)       (by risk)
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
4. **Approve the acceptance tests.** Before writing code, the agent drafts the few tests that say
   the issue is done, shows which fail today and stops. You review them and move them to
   `tests/acceptance/`, where [the agent can't edit them](#acceptance-tests).
5. **Let it run.** When the agent tries to stop, the changed files get formatted and
   `scripts/check.sh` runs every check and lists the ones that failed. While any fails, the agent
   can't stop (after 3 failed attempts it stops and hands control back to you). Dangerous
   commands stay blocked.
6. **Review by risk** (see below). Read the tests first.
7. **Ship it with the `pr` skill.** It checks the Definition of Done, suggests a title and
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
| `acceptance-tests` | Drafts the acceptance tests of an issue before the code exists, shows which fail and stops for your review. |
| `review` | A reviewer subagent with a clean context reviews the branch against its issue. You see its report, plus the agent's opinion on each finding. |
| `pr` | Checks the Definition of Done, proposes the PR, then commits, pushes and opens it. Only runs when you ask for it. |
| `docs-sync` | Finds docs that no longer match the code. Run it weekly or before a release. |

Call them as `/review` in Claude Code and Copilot, or `$review` in Codex.

### Acceptance tests

They are shorter to review than the whole change, and they check the result the way a user would.
Once you approve them, the agent can read and run them but not change them, so it can't make a test
pass by editing it.

**Approving them.** The agent can't create files in `tests/acceptance/` either, so it writes them in
`tests/acceptance-draft/`. When you're happy with them, run this yourself from the project's root:

```bash
mv -i tests/acceptance-draft/* tests/acceptance/
git add tests/acceptance && git commit -m "test: acceptance tests for #42"
```

Then tell the agent to implement. To reject them, say what to change or delete the drafts.

**Working with the Stop gate.** These tests fail until the feature exists, and that's the point:

- **While they are drafts,** git ignores them. With no other changes in the working tree the gate
  has nothing to verify, so the agent can stop and wait for you. That's why this step comes before
  any code. They can't be committed by accident or reach CI either.
- **Once you move them,** the gate keeps the agent working until they pass. This needs
  `scripts/check.sh` to run them: if your test command doesn't pick up `tests/acceptance/`,
  [add a `run` line](#changing-the-gate). If they take over about 2 minutes, run them in CI instead:
  the gate won't check them, but the PR will.
- **If your test runner finds every test in the repo,** exclude `tests/acceptance-draft/` in its
  configuration. Otherwise a draft written halfway through an issue makes the check fail.

**When a test is wrong.** Sometimes the test is the bug, or the requirement changed:

1. Edit it yourself in `tests/acceptance/`, or ask the agent for a corrected copy in
   `tests/acceptance-draft/` with the same name.
2. If the agent wrote it, compare them with
   `diff tests/acceptance/<file> tests/acceptance-draft/<file>` and move it with the same `mv -i`,
   which asks before replacing.
3. Commit it on its own and say why. `git log -- tests/acceptance` then shows every change to
   what "done" means.

If this happens in the middle of the work, the gate may send the agent back before it hands control
to you, because the old test still fails.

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
| [Acceptance tests](#acceptance-tests) | `tests/acceptance/`, `tests/acceptance-draft/` | | | |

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
| Editing the gate: `.leash/hooks/`, `scripts/check.sh` and `.claude/settings*.json` | yes | yes, plus `.github/hooks/` and `.codex/` settings | yes, plus `.github/hooks/` and `.codex/` settings |
| Changing the approved tests in `tests/acceptance/` | yes | yes | yes |
| Force pushes | only in auto mode, unless you ask for one | yes | yes |

These rules stop mistakes, not a determined bypass. What they can't block:

- **All agents:** they look at the command's text, so a script that does the same thing gets
  through (`python -c "open('scripts/check.sh', 'w')"`, a `make` target that runs `rm -rf`). So
  does a search of a whole folder that happens to include a `.env`.
- **All agents:** the files your check depends on, such as `package.json` scripts, test
  helpers and configuration, or the tests outside `tests/acceptance/`. Look at those in the diff.
- **Claude Code:** rules match how a command is usually written. `/bin/rm -rf`, `bash -c "…"` or
  `git -C dir clean` get past them and are left to the permission mode. In the other direction,
  any git command that contains ` --hard` is blocked, even in a commit message. In
  `tests/acceptance/` they cover the edit tools, redirections and the usual `sed`, `tee`, `mv`, `cp`
  and `rm`, but not `git mv`, `git rm` or `rm -r tests`.
- **Codex:** rules only match how a command starts, so `gh api …/merge`, `git checkout HEAD -- …`
  and edits to the gate files or `tests/acceptance/` depend on the `guard.sh` hook. It doesn't run
  until you trust the project and approve it with `/hooks`, and Codex doesn't call it for every tool.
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
- **Only what the agent can't see in the code.** Exact commands, decisions and constraints. No
  folder maps: they go stale, and the agent can list the files itself.
- **Goals and reasons, not steps in capitals.** Say what you want and why, in plain sentences, so
  the agent knows when a rule doesn't apply. Real procedures go in skills.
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
