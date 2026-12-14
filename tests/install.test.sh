#!/usr/bin/env bash
# Tests for install.sh. Usage: bash tests/install.test.sh
# Installs into throwaway repos and checks the result. No dependencies beyond bash and git.
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0
current=""

new_repo() {
  local dir="$work/$1"
  mkdir -p "$dir" && git -C "$dir" init -q
  echo "$dir"
}
install() { bash "$root/install.sh" "$@" > "$work/out.log" 2>&1; }
fail() { echo "  ✗ $current: $*"; failures=$((failures + 1)); }
assert_file() { [ -f "$1/$2" ] || fail "missing $2"; }
assert_no_file() { [ ! -e "$1/$2" ] || fail "unexpected $2"; }
assert_link() { [ -L "$1/$2" ] && [ -f "$1/$2/SKILL.md" ] || fail "$2 is not a working symlink"; }
assert_contains() { grep -q -- "$3" "$1/$2" || fail "$2 does not contain: $3"; }
assert_output() { grep -q -- "$1" "$work/out.log" || fail "output does not contain: $1"; }
test_case() { current="$1"; echo "• $1"; }

test_case "claude in an empty repo"
d="$(new_repo claude)"
install --agent claude --dir "$d" || fail "install failed: $(cat "$work/out.log")"
for f in AGENTS.md CLAUDE.md scripts/check.sh .github/workflows/check.yml \
         .agents/skills/pr/SKILL.md .agents/agents/reviewer.md .leash/hooks/verify.sh \
         .claude/settings.json .claude/agents/reviewer.md; do assert_file "$d" "$f"; done
for s in pr review docs-sync; do assert_link "$d" ".claude/skills/$s"; done
assert_contains "$d" .claude/agents/reviewer.md "tools: Read, Grep, Glob, Bash"
assert_contains "$d" .claude/agents/reviewer.md "Review order:"
assert_contains "$d" .gitignore "--- Leash ---"
assert_no_file "$d" .codex
assert_no_file "$d" .github/hooks
[ -x "$d/.leash/hooks/verify.sh" ] || fail "verify.sh is not executable"

test_case "codex and copilot"
d="$(new_repo multi)"
install --agent codex,copilot --dir "$d" || fail "install failed"
for f in .codex/hooks.json .codex/config.toml .codex/rules/leash.rules .codex/agents/reviewer.toml \
         .github/hooks/leash.json .github/agents/reviewer.agent.md; do assert_file "$d" "$f"; done
assert_contains "$d" .codex/agents/reviewer.toml 'name = "reviewer"'
assert_contains "$d" .codex/agents/reviewer.toml "developer_instructions = '''"
assert_contains "$d" .github/agents/reviewer.agent.md "tools: \['read', 'search', 'execute'\]"
assert_no_file "$d" CLAUDE.md
assert_no_file "$d" .claude
assert_output "trust the project"

test_case "existing project: nothing is overwritten"
d="$(new_repo existing)"
mkdir -p "$d/.claude" "$d/.codex" "$d/scripts"
echo '{"mine": true}' > "$d/.claude/settings.json"
echo 'model = "mine"' > "$d/.codex/config.toml"
echo "# My agents" > "$d/AGENTS.md"
echo "my check" > "$d/scripts/check.sh"
install --agent claude,codex --dir "$d" || fail "install failed"
assert_contains "$d" .claude/settings.json '"mine": true'
assert_contains "$d" .codex/config.toml 'model = "mine"'
assert_contains "$d" AGENTS.md "# My agents"
assert_contains "$d" scripts/check.sh "my check"
assert_file "$d" .claude/settings.leash.json
assert_file "$d" .codex/config.leash.toml
assert_file "$d" .codex/hooks.json
assert_no_file "$d" .codex/hooks.leash.json
assert_output "Stop gate is NOT active"
assert_output ".claude/settings.leash.json → .claude/settings.json"

test_case "running twice adds nothing"
install --agent claude,codex --dir "$d" || fail "second install failed"
grep -q '^  + ' "$work/out.log" && fail "second run added files: $(grep '^  + ' "$work/out.log")"
[ "$(grep -c -- '--- Leash ---' "$d/.gitignore")" = 1 ] || fail ".gitignore block appended twice"

test_case "ci: gitlab detected from the remote, none skips it"
d="$(new_repo gitlab)"
git -C "$d" remote add origin git@gitlab.com:acme/app.git
install --agent claude --dir "$d" || fail "install failed"
assert_file "$d" .gitlab-ci.yml
assert_no_file "$d" .github/workflows
d="$(new_repo noci)"
install --agent claude --ci none --dir "$d" || fail "install failed"
assert_no_file "$d" .gitlab-ci.yml
assert_no_file "$d" .github/workflows

test_case "invalid options fail"
d="$(new_repo invalid)"
install --dir "$d" && fail "accepted a missing --agent"
install --agent cursor --dir "$d" && fail "accepted an unknown agent"

test_case "verify.sh blocks with JSON while check.sh fails"
d="$(new_repo verify)"
install --agent claude --dir "$d" || fail "install failed"
git -C "$d" add -A && git -C "$d" -c user.email=t@t -c user.name=t commit -qm init
printf '#!/usr/bin/env bash\necho "boom \\"x\\""; exit 1\n' > "$d/scripts/check.sh"
out="$(echo "{\"session_id\":\"test-$$\",\"cwd\":\"$d\"}" | bash "$d/.leash/hooks/verify.sh")"
printf '%s' "$out" | grep -q '^{"decision":"block","reason":"Verification' || fail "no block decision: $out"
if command -v python3 >/dev/null; then
  printf '%s' "$out" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null || fail "invalid JSON: $out"
fi
printf '#!/usr/bin/env bash\nexit 0\n' > "$d/scripts/check.sh"
out="$(echo "{\"session_id\":\"test-$$\",\"cwd\":\"$d\"}" | bash "$d/.leash/hooks/verify.sh")"
[ -z "$out" ] || fail "passing check still printed: $out"

test_case "guard.sh denies dangerous commands"
for cmd in 'git push --force' 'rm -rf dist' 'cat .env'; do
  out="$(printf '{"toolName":"bash","toolArgs":"{\\"command\\":\\"%s\\"}"}' "$cmd" | bash "$root/.leash/hooks/guard.sh")"
  printf '%s' "$out" | grep -q '"permissionDecision":"deny"' || fail "did not deny: $cmd"
done
out="$(printf '{"toolName":"bash","toolArgs":"{\\"command\\":\\"git push origin main\\"}"}' | bash "$root/.leash/hooks/guard.sh")"
[ "$out" = "{}" ] || fail "denied a safe command: $out"

echo
if [ "$failures" -gt 0 ]; then echo "$failures failure(s)"; exit 1; fi
echo "All tests passed"
