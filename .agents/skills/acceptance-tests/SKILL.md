---
name: acceptance-tests
description: Draft the acceptance tests for an issue before implementing it, show which fail today and stop for review. Use after the plan is approved and before writing code, or when a test in tests/acceptance/ looks wrong.
---

Write the tests that will say the issue is done. Only a human changes `tests/acceptance/`: you
write drafts in `tests/acceptance-draft/`, which git ignores, and the user moves them.

## Before implementing
1. Read the issue, the approved plan and the tests already in `tests/acceptance/`.
2. Run `git status --short`. If there are uncommitted changes, tell the user and stop: the Stop
   hook only lets you stop with failing drafts while there is nothing else to verify.
3. Ask yourself what could look right and still be wrong, and write a test for that. Rules:
   - Few tests: about one per acceptance criterion. Leave the details to the unit tests.
   - Test what a user sees, through the public interface (HTTP, CLI, UI, exported API). No
     mocks of the project's own code, and nothing that depends on how it's implemented.
   - Hard to game: prefer end-to-end, property (holds for many generated inputs) or
     differential tests (compared with a reference or the old behavior) over one fixed example
     that a hardcoded value would pass.
   - Use the project's test framework. No new dependencies unless the plan includes them.
4. Write them directly in `tests/acceptance-draft/`, with names that don't exist in
   `tests/acceptance/`. Both folders have the same depth, so relative imports survive the move.
   Create nothing outside that folder: no stubs and no implementation.
5. Run only the drafts. Each one must fail because the behavior is missing, not because of a typo
   or broken setup. Delete what the run generated there (such as `__pycache__`).
6. Show the user:
   - a table: test · criterion it covers · fails or passes today, and why. If one already passes,
     say what it protects;
   - what these tests don't cover;
   - whether `scripts/check.sh` will run `tests/acceptance/`. If not, propose the exact `run` line,
     or the CI step if they are too slow for it. Only the user edits `scripts/check.sh`;
   - the commands to approve them, with the issue number:
     ```bash
     mv -i tests/acceptance-draft/* tests/acceptance/
     git add tests/acceptance && git commit -m "test: acceptance tests for #<n>"
     ```
7. **Stop.** Don't move the files and don't start implementing. If the user asks for changes, edit
   the drafts and show them again.

When the user says they are in place, check that the drafts folder is empty and run the tests from
`tests/acceptance/` once. Then implement until they pass.

## If an approved test is wrong
Don't work around it, and don't bend the code to satisfy it. Write the corrected copy in
`tests/acceptance-draft/` with the same file name, explain what the test says, what it should say
and why, show the diff between both files, and give the user the `mv -i` command (it asks before
replacing). Then stop. The Stop hook may send you back while the old test fails: repeat that you
are waiting for the user instead of changing anything else.
