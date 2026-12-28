#!/usr/bin/env bash
# Full project verification: used by the agent's Stop hook, by CI, and by you.
# Runs every check, then lists the ones that failed. Fails until you add at least one.
# Keep it under ~2 minutes: slower checks belong in CI.
set -euo pipefail
cd "$(dirname "$0")/.."

ran=0
failed=()
run() {
  [ $# -gt 0 ] || { echo "✗ scripts/check.sh has a \"run\" with no command." >&2; exit 1; }
  ran=$((ran + 1))
  echo "▶ $*"
  "$@" && return
  failed+=("$*")
  [ "$BASH_SUBSHELL" -eq 0 ]  # Inside a pipe or ( ) the list is lost, so fail right away.
}

# --- Uncomment / adapt for your stack: one "run <command>" per check -----
# If it needs a pipe, && or cd: run bash -o pipefail -c "cd web && npm test"

# Node / TypeScript
# run npm run typecheck
# run npm run lint
# run npm test --silent

# Python
# run ruff check .
# run mypy .
# run pytest -q

# Go
# run go vet ./...
# run go test ./...

# --- Result: leave this at the end ---------------------------------------

if [ "$ran" -eq 0 ]; then
  {
    echo "✗ scripts/check.sh is not configured: nothing has been verified."
    echo "  Add the project's test, typecheck and lint commands to it, one \"run <command>\" per line."
    echo "  Agents: only a human edits this file. Don't change it or work around it: find the right"
    echo "  commands, propose the exact lines to the user and ask them to add them."
  } >&2
  exit 1
fi

if [ ${#failed[@]} -gt 0 ]; then
  {
    echo
    echo "✗ ${#failed[@]} of $ran checks failed:"
    printf '  - %s\n' "${failed[@]}"
  } >&2
  exit 1
fi

echo "✓ All checks passed ($ran)"
