#!/usr/bin/env bash
# Stop hook for Claude Code, Codex and GitHub Copilot.
# When the agent thinks it's done: format the changed files, then run scripts/check.sh
# (or .leash/check.sh in personal mode, when the project has no scripts/check.sh).
# If the check fails, answer {"decision":"block","reason":...} on stdout (exit 0): the agent
# can NOT stop and gets the error to fix. This JSON answer is the one all three agents accept.
# After MAX_ATTEMPTS failed attempts it lets the agent stop (to avoid looping) and warns.
set -uo pipefail
MAX_ATTEMPTS=3

input="$(cat)"

# Read a string field from the hook's JSON input (no jq). Accepts several names.
field() {
  local name value
  for name in "$@"; do
    value="$(printf '%s' "$input" | sed -n "s/.*\"$name\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" | head -n 1)"
    [ -n "$value" ] && { printf '%s' "$value"; return; }
  done
}

json_escape() {
  awk 'BEGIN { ORS = "" }
       { gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); gsub(/\t/, "\\t"); gsub(/\r/, "");
         if (NR > 1) print "\\n"; print }'
}

# Personal mode: this .leash/ can be in the main checkout while the agent works in a worktree.
leash="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

cwd="$(field cwd)"
[ -n "$cwd" ] && [ -d "$cwd" ] && cd "$cwd"
root="$(git rev-parse --show-toplevel 2>/dev/null)" && cd "$root"

# The project's script, or the personal one if it has none.
script() {
  if [ ! -f "scripts/$1" ] && [ -f "$leash/$1" ]; then
    printf '%s' "${leash#"$(pwd -P)"/}/$1"
  else
    printf '%s' "scripts/$1"
  fi
}
check="$(script check.sh)"
format="$(script format.sh)"

# No changes in the working tree → nothing to verify (e.g. it only answered a question).
changed="$( { git diff --name-only HEAD 2>/dev/null; git ls-files --others --exclude-standard; } | sort -u)"
[ -z "$changed" ] && exit 0

# Format every changed file that still exists. Never blocks.
if [ -f "$format" ]; then
  printf '%s\n' "$changed" | while IFS= read -r file; do
    [ -f "$file" ] && bash "$format" "$file" >/dev/null 2>&1
  done
fi

session_id="$(field session_id sessionId)"
counter="${TMPDIR:-/tmp}/leash-verify-${session_id:-default}"
attempts="$(cat "$counter" 2>/dev/null || echo 0)"

if output="$(bash "$check" 2>&1)"; then
  rm -f "$counter"
  exit 0
fi

attempts=$((attempts + 1))
# Without the counter (e.g. a sandbox with no writable temp folder) every attempt would look like
# the first one and the agent could never stop.
if ! { echo "$attempts" > "$counter"; } 2>/dev/null; then
  echo "⚠️  scripts/check.sh fails, and Leash can't count attempts (can't write $counter). Allowing stop: review manually." >&2
  exit 0
fi

if [ "$attempts" -ge "$MAX_ATTEMPTS" ]; then
  rm -f "$counter"
  {
    echo "⚠️  $check still fails after $MAX_ATTEMPTS attempts. Allowing stop, but this work is NOT verified."
    echo "--- last lines of output ---"
    printf '%s\n' "$output" | tail -n 15
  } >&2
  exit 0
fi

reason="$(
  echo "Verification ($check) failed. The task is not done."
  echo "Fix what it reports below, without modifying tests to make them pass. Attempt $attempts/$MAX_ATTEMPTS."
  echo "--- last lines of output ---"
  printf '%s\n' "$output" | tail -n 60
)"
printf '{"decision":"block","reason":"%s"}\n' "$(printf '%s' "$reason" | json_escape)"
exit 0
