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
2. **Describe your project.** Fill in `AGENTS.md`: what the project is, the repo map, the
   commands. Already have one? Ask the agent to convert it to this format.
3. **Sign in to the GitHub CLI** (`gh auth login`). The `pr` and `review` skills use it.
4. **Codex only:** open Codex in the project, trust it, and approve the Leash hooks with
   `/hooks`. Codex ignores `.codex/` until you do.
5. **Tell the reviewer what matters.** Write the worst failure in this repo in `REVIEW.md`.
6. **GitHub only:** put real owners in `.github/CODEOWNERS` and
   [protect your default branch](#protect-the-default-branch). Until you do, a PR with failing
   checks can still be merged.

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
   `scripts/check.sh` runs every check and lists the ones that failed. While any fails, the agent
   can't stop (after 3 failed attempts it stops and hands control back to you). Dangerous
   commands stay blocked.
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

The reviewer reads `REVIEW.md`: the worst failure in this repo (always Important), what counts as
evidence and what to skip. It lists at most five nits, so reviews don't turn into endless rounds.

## What gets installed

| | Common | Claude Code | GitHub Copilot | Codex |
|---|---|---|---|---|
| Instructions | `AGENTS.md` | `CLAUDE.md` → `@AGENTS.md` | reads `AGENTS.md` | reads `AGENTS.md` |
| Skills | `.agents/skills/` | one symlink per skill in `.claude/skills/` | reads `.agents/skills/` | reads `.agents/skills/` |
| Reviewer | `.agents/agents/reviewer.md` | `.claude/agents/reviewer.md` | `.github/agents/reviewer.agent.md` | `.codex/agents/reviewer.toml` |
| Stop gate | `.leash/hooks/verify.sh` | `.claude/settings.json` | `.github/hooks/leash.json` | `.codex/hooks.json` |
| [Blocked commands](#blocked-commands) | | `permissions.deny` in `.claude/settings.json` | `.leash/hooks/guard.sh` | `.codex/rules/leash.rules` and `.leash/hooks/guard.sh` |
| Verification | `scripts/check.sh`, `scripts/format.sh`, CI | | | |
| Review rules | `REVIEW.md`, and `.github/CODEOWNERS` with GitHub CI | | | |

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
| Force pushes | auto mode blocks them unless you ask for one | yes | yes |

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

For a hard limit, use your agent's sandbox, and
[protect your default branch](#protect-the-default-branch) on GitHub.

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

### Protect the default branch

Hooks and blocked commands only work where your agent loads them. CI plus branch rules is the gate
that always holds, but only if GitHub requires it: **without these rules, a PR with failing checks
can be merged.** Leash can't turn them on for you.

First configure `scripts/check.sh` and open a PR, so that GitHub has seen the `check` job run.
Then go to **Settings → Rules → Rulesets → New ruleset → New branch ruleset**, set the enforcement
status to **Active**, choose the default branch as the target and turn on:

- [ ] **Require a pull request before merging**, with at least one required approval and:
  - [ ] **Dismiss stale pull request approvals when new commits are pushed**
  - [ ] **Require review from Code Owners**
  - [ ] **Require conversation resolution before merging**
- [ ] **Require status checks to pass before merging**, with:
  - [ ] the check `check` (the job in `.github/workflows/check.yml`; if you rename one, rename the
    other), and **GitHub Actions** as its source instead of any source, so nothing else can report
    it as passed
  - [ ] **Require branches to be up to date before merging**
- [ ] An empty **Bypass list**, so the rules apply to admins too

**Working alone?** Set the required approvals to 0 and leave the Code Owners review off: nobody can
approve their own PR, and the ones your agent opens with your account are yours. Keep the rest.

**Code owners.** `.github/CODEOWNERS` asks the right people to review changes to the gate, the
acceptance tests and the dependencies. Replace every `@<OWNER>` in it with users or teams that have
write access; until you do, GitHub ignores those lines. It only blocks a merge with the Code Owners
rule on. If you already had a `CODEOWNERS` (in the root, `.github/` or `docs/`), the installer
leaves it alone, because GitHub reads only one: copy
[Leash's paths](template/ci/github/CODEOWNERS) into it.

**Test it: a PR with a broken test can't be merged.**

1. Create a branch, break a test on purpose, push it and open a PR (not a draft).
2. Wait for `check` to fail and run `gh pr checks --required`. It must list `check` as failed. If it
   says there are no required checks, the rule isn't active or the name is wrong.
3. Open the PR as an admin. Merging must be blocked because of `check`, with no option to bypass
   the rules.
4. Fix the test and push. `check` passes and stops blocking the merge. Close the PR and delete the
   branch.

If you still use classic branch protection rules, the names are the same, except that the last point
is **Do not allow bypassing the above settings**. On private repositories, both kinds of rules
need a paid GitHub plan. More in GitHub's docs on
[rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets)
and [code owners](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners).

### Where the gates apply

Not every gate holds in every place your agent runs. For **Claude Code**:

| | Local | Local with `/sandbox` | Cloud session with one repository | Project thread, or cloud session with several repositories |
|---|---|---|---|---|
| Deny rules | yes | yes, and sandboxed scripts can't get around the file rules | yes | **no** |
| Stop gate | yes | yes, it runs outside the sandbox | yes | **no** |
| CI | yes | yes | yes | yes |
| Branch protection | if you turned it on | if you turned it on | if you turned it on | if you turned it on |

CI reports a broken change, but only branch protection stops the merge. **Without it, nothing stops
a cloud thread from merging a broken change:** the thread has no Stop gate, no rule against merging,
and can push to any branch. [Protect your default branch](#protect-the-default-branch) before you
use them.

**Sandbox.** It limits, at the operating system level, where the agent's shell commands can write
and what they can connect to. To turn it on:

1. On Linux and WSL2, install its two dependencies, then restart Claude Code. macOS needs nothing.
   ```bash
   sudo apt-get install bubblewrap socat
   ```
   Some Ubuntu versions also need an
   [AppArmor profile](https://code.claude.com/docs/en/sandbox-troubleshooting#add-an-apparmor-profile-for-bubblewrap).
2. Run `/sandbox` in Claude Code and pick a mode. If it only shows a **Dependencies** tab, something
   from step 1 is missing. The choice is saved for you alone, in `.claude/settings.local.json`.
3. Use HTTPS for your git remote (`git remote set-url origin https://github.com/OWNER/REPO.git`, in
   your own terminal). The sandbox hides your SSH keys, so SSH remotes need extra setup. The first
   connection to `github.com` can ask for your approval.
4. Test it: ask Claude to run `touch ~/sandbox-probe` and don't approve a retry outside the sandbox.
   It must fail with `Read-only file system` (`Operation not permitted` on macOS).

If the sandbox can't start, Claude Code warns you and runs commands without it. To make it refuse to
start instead, set `"failIfUnavailable": true` under `"sandbox"` in `~/.claude/settings.json`. Hooks
run outside the sandbox with your full access, and `verify.sh` runs your tests, so code the agent
wrote runs there too. For a hard boundary, run everything in a container or a VM.

**Cloud sessions.** They work on a fresh clone, so only what you commit reaches them, and
`scripts/check.sh` needs your dependencies installed in the cloud environment. A session loads
`.claude/settings.json` only if it started with one repository and you added no others. Project
threads and Claude Tag sessions never load it.

**Don't put real secrets in a cloud environment's variables.** Every command the agent runs can read
them, and so can anyone who uses that environment. In a thread there isn't even a deny rule in the
way. Use test values, or a
[network secret](https://code.claude.com/docs/en/cloud-environments#add-network-secrets), which stays
outside the session's machine.

**Other agents.** CI and branch protection work the same with all of them. Hooks don't:

- **GitHub Copilot:** its cloud agent runs `.github/hooks/`, so the Stop gate and `guard.sh` apply
  once that folder is on your default branch. In the CLI's own sandbox, hooks run *inside* it, so
  your check can fail for lack of access.
- **Codex:** its docs don't say that Codex Cloud loads a repository's hooks or rules. Count only on
  CI and branch protection there.

This comes from the docs of
[Claude Code](https://code.claude.com/docs/en/cloud-environments#what-carries-over-from-your-setup),
[Copilot](https://docs.github.com/en/copilot/reference/hooks-reference) and
[Codex](https://learn.chatgpt.com/docs/hooks) as of December 2026.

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
template/     project files copied once: AGENTS.md, REVIEW.md, scripts/, docs/, ci/
install.sh    the installer
site/         the landing page (deployed to GitHub Pages)
tests/        bash tests/install.test.sh
```

## License

[MIT](LICENSE)
