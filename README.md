# Leash

**Put your coding agent on a leash.** Let it run on its own, and let your project's checks
decide when the work is done.

Leash is a drop-in workflow for [Claude Code](https://claude.com/claude-code) (and any agent
that reads `AGENTS.md`, like Codex). You decide what to build and you review it; the agent
plans, writes the code and opens the PR. In between, automated gates keep it honest: the
agent can't call a task done while your tests, typecheck or lint are failing.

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

```bash
git clone https://github.com/danitome24/leash.git ~/.leash
~/.leash/install.sh /path/to/your/project
```

The installer never overwrites anything. If a file already exists, it leaves it alone and
tells you, so you can merge it by hand.

Then make it yours (about 10 minutes):

1. **Tell it how to verify your project.** Put your test, typecheck and lint commands in
   `scripts/check.sh` and your formatter in `scripts/format.sh`. Examples for Node, Python
   and Go are already in there.
2. **Describe your project.** Fill in `AGENTS.md`: what the project is, the repo map, the
   commands. Already have one? Ask the agent to convert it to this format.
3. **Keep the CI you use.** GitHub Actions and GitLab CI are both included; delete the other.
4. **Sign in to the GitHub CLI** (`gh auth login`). `/pr` and `/review` use it.

**Requirements:** Claude Code v2.1.83+ (for auto mode), `git`, `gh`, and bash.

## How you work with it

```
Issue  →  Plan  →  Implement  →  Review  →  PR  →  You merge
          (plan mode)  (auto mode, gated)   (by risk)
```

1. **Write an issue.** What, why and acceptance criteria.
2. **Start a session for it**, ideally in its own worktree so several issues can run in
   parallel:
   ```bash
   claude --worktree 42-login-oauth
   ```
   Claude Code creates the worktree and starts the session inside it. Then tell the agent:
   *"work on #42"*. Using another agent? Create the worktree yourself with
   `git worktree add ../myproject-42 -b 42-login-oauth` and start it there.
3. **Approve the plan.** Sessions start in plan mode, so the agent can't edit anything yet.
   It reads the issue and the docs and proposes a plan with a **risk level**. If the work is
   too big for one session, it proposes how to split the issue.
4. **Let it run.** Approve the plan in auto mode. Every edited file gets formatted, and the
   agent can't stop while `scripts/check.sh` fails (after 3 failed attempts it stops and
   hands control back to you). Dangerous commands stay blocked.
5. **Review by risk** (see below). Read the tests first.
6. **Ship it with `/pr`.** It checks the Definition of Done, suggests a title and body and
   opens the PR with `Closes #42`. A human always merges.

### Commands

| Command | What it does |
|---|---|
| `/review [base]` | A reviewer subagent with a clean context reviews the branch against its issue. You see its report, plus the agent's opinion on each finding. |
| `/pr [notes]` | Checks the Definition of Done, proposes the PR, then commits, pushes and opens it. |
| `/docs-sync [path]` | Finds docs that no longer match the code. Run it weekly or before a release. |

### Review by risk

| Risk | Examples | Review |
|---|---|---|
| Low | config, copy, local refactors covered by tests | Green CI and a quick look at the diff |
| Medium | business logic, internal APIs | `/review`, then read the diff and the tests |
| High | auth, payments, data, migrations, public APIs | `/review` (ideally another model too), a full human review and a security pass |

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
2. The format hook and the command allowlist, once approving commands or fixing formatting
   gets annoying.
3. `/pr`, once writing PR descriptions gets tedious.
4. `/review`, once review becomes your bottleneck.
5. `/docs-sync`, once `docs/` starts growing.

## Updating

```bash
git -C ~/.leash pull
~/.leash/install.sh /path/to/your/project
```

The installer only adds files that are missing. Files you already customized are listed but
never touched, so you can compare them with `~/.leash/template/` and merge what you want.

## License

[MIT](LICENSE)
