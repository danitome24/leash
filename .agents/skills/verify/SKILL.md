---
name: verify
description: Run the project and check that the task does what its issue asks for, criterion by criterion, with real output or a screenshot. Use after implementing a task and before saying the work is done or opening the PR.
---

`scripts/check.sh` proves the test suite passes. This skill proves the task does what was
asked when the project actually runs.

## How to run this project
<!--
Fill this in once per project, by hand or with your agent. Replace every line marked
TODO(verify) and delete the marker, or write "not needed" if it doesn't apply.
- Commands must work from a clean clone: no files, services or data that only exist on your machine.
- Commands must work headless: no prompts, no browser window, nobody clicking.
- Write the names of the environment variables it needs, never their values.
- Library or CLI with nothing to start? Under "Start", write how to call it: a short script
  that imports the built package, or the command itself.
-->
- Install: TODO(verify) — e.g. `npm ci`
- Configuration: TODO(verify) — e.g. `cp .env.example .env`; needs `DATABASE_URL`
- Start: TODO(verify) — e.g. `npm run dev > "$TMPDIR/app.log" 2>&1 &`
- Ready when: TODO(verify) — e.g. `curl -fsS localhost:3000/health` answers
- Test data: TODO(verify) — e.g. `npm run db:seed`; test user `demo@example.com`
- Exercise it: TODO(verify) — e.g. `curl` for the API, a headless Playwright script for the pages
- Stop: TODO(verify) — e.g. `kill %1 && docker compose down`

## If something is missing
If a line above that you need still says TODO(verify), or a command fails, don't guess what
would have happened: an invented result is worse than none, because the user will trust it.
1. Look for the answer in the README, the manifest and the CI config, and try it.
2. If it works, use it and propose the exact line to the user, so the next run has it.
3. If it doesn't, report the points it affects as "Not verified", with what is
   missing or the error you got.

## Verify the task
1. List what has to be true for the task to be done. Take it from the first of these that exists:
   - The issue: the number the branch name starts with (`<n>-<slug>`). Read it with
     `gh issue view <n>` and use its acceptance criteria.
   - What the user asked for in this session.
   - The diff: what behaves differently now.
   Tell the user which one you used. Don't drop or reword a criterion because it's hard to
   check: the user decides what counts as done.
2. Read the diff too, even if there is an issue, and add any behavior change the list doesn't
   cover. If nothing on the list can be seen by running the project (only docs, for example),
   check each point by reading the files and skip to the report.
3. Install, start and load the test data with the commands above. Use only local or test
   services and data, because this step can write and delete.
4. Check every point on the list the way a user would: call the endpoint, open the page, run
   the command, import the library. Running the test suite again doesn't count.
5. Try something that should fail in what you changed, such as invalid input, a missing
   permission or a record that doesn't exist. Check that it fails the way it should.
6. For anything visual, take a screenshot and look at it. Save it outside the repository, so
   it doesn't end up in a commit.
7. Stop everything you started, even if a step failed.

If a point isn't met, the task isn't done: fix it and verify again from step 3, because output
from before the fix proves nothing. If you can't fix it, report it as not met.

## Report
Show this to the user. The `pr` skill copies it into the PR.

- **Checked against:** the issue, the user's request or the diff.
- **Each point:** Met / Not met / Not verified, with the exact command or steps and the real
  output or the screenshot's path. For "Not verified", say why.
- **Should fail:** what you tried, and the real output.

Copy the output as it is and shorten it only by cutting lines, marking each cut with `[...]`.
The one thing to replace is secrets and personal data (tokens, passwords, cookies, connection
strings, real users' data): write `[redacted]` instead, because this ends up in the PR. If a
screenshot shows any, take it again without them.
