# Acceptance tests

The tests that say an issue is done, approved by a human before the code is written. They check
the result the way a user would, through the public interface.

**Only a human changes this folder.** Agents can read and run these tests, but not edit, add or
delete them:

1. The agent writes its proposal in `tests/acceptance-draft/` (ignored by git).
2. You review it and move it here, from the root of the project:
   `mv -i tests/acceptance-draft/* tests/acceptance/`
3. You commit it: `git add tests/acceptance && git commit -m "test: acceptance tests for #<n>"`

To correct a test, edit it here yourself, or ask the agent for a corrected copy in
`tests/acceptance-draft/` and move it the same way.
