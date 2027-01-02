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
assert_not_contains() { ! grep -q -- "$3" "$1/$2" || fail "$2 contains: $3"; }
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
assert_not_contains "$d" .claude/settings.json "defaultMode"
assert_no_file "$d" .codex
assert_no_file "$d" .github/hooks
[ -x "$d/.leash/hooks/verify.sh" ] || fail "verify.sh is not executable"

test_case "the instructions stay short and plain"
[ "$(wc -l < "$root/template/AGENTS.md")" -lt 90 ] || fail "template/AGENTS.md has 90 lines or more"
grep -qi "repo map" "$root/template/AGENTS.md" && fail "template/AGENTS.md has a repo map"
shouting="$(grep -rnwE "NOT|DON'T|DO|DID|MUST|NEVER|ALWAYS|ONLY|SHOULD|BEFORE|AFTER|EXACTLY|IMPORTANT|INDEX" \
  "$root/template/AGENTS.md" "$root/template/docs" "$root/.agents")"
[ -z "$shouting" ] || fail "all-caps emphasis: $shouting"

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

test_case "CODEOWNERS and REVIEW.md: which --ci installs them"
d="$(new_repo owners-github)"
install --agent claude,codex,copilot --ci github --dir "$d" || fail "install failed"
assert_file "$d" .github/CODEOWNERS
assert_file "$d" REVIEW.md
assert_no_file "$d" ci
for path in /.github/ /.claude/ /.leash/ /scripts/check.sh package.json pyproject.toml go.mod; do
  assert_contains "$d" .github/CODEOWNERS "^$path  *@<OWNER>\$"
done
# "<" can't be part of a GitHub name, so an unedited file can't point to anyone's account.
grep -v '^#' "$d/.github/CODEOWNERS" | grep '@' | grep -qv '@<OWNER>$' && fail "CODEOWNERS names a real account"
assert_output "Replace every @<OWNER> in .github/CODEOWNERS"
assert_output "Protect your default branch"
assert_output "^  4. Codex"
assert_output "^  7. Protect"
for ci in gitlab none; do
  d="$(new_repo "owners-$ci")"
  install --agent claude --ci "$ci" --dir "$d" || fail "install failed"
  assert_file "$d" REVIEW.md
  assert_no_file "$d" .github
  assert_no_file "$d" CODEOWNERS
  grep -q "OWNER\|default branch" "$work/out.log" && fail "--ci $ci talks about GitHub: $(cat "$work/out.log")"
done

test_case "CODEOWNERS and REVIEW.md: existing ones are kept, wherever GitHub reads them"
for file in .github/CODEOWNERS CODEOWNERS docs/CODEOWNERS; do
  d="$(new_repo "owners-in-$(dirname "$file")")"
  mkdir -p "$d/$(dirname "$file")"
  echo "* @acme/core" > "$d/$file"
  echo "my rules" > "$d/REVIEW.md"
  install --agent claude --ci github --dir "$d" || fail "install failed"
  [ "$(cat "$d/$file")" = "* @acme/core" ] || fail "$file was changed"
  [ "$(cat "$d/REVIEW.md")" = "my rules" ] || fail "REVIEW.md was changed"
  [ "$(find "$d" -name CODEOWNERS | wc -l)" -eq 1 ] || fail "added a second CODEOWNERS next to $file"
  assert_output "^  = $file\$"
  assert_output "Your $file was left as is"
done
d="$(new_repo owners-filled)"
install --agent claude --ci github --dir "$d" || fail "install failed"
sed 's/^\([^#].*\)@<OWNER>/\1@acme\/core/' "$d/.github/CODEOWNERS" > "$work/owners" && cp "$work/owners" "$d/.github/CODEOWNERS"
install --agent claude --ci github --dir "$d" || fail "second install failed"
grep -q "CODEOWNERS with\|left as is" "$work/out.log" && fail "asks to fill in a CODEOWNERS that is already filled in"

test_case "every generated reviewer reads REVIEW.md and limits nits"
d="$work/owners-github"
for file in .agents/agents/reviewer.md .claude/agents/reviewer.md .codex/agents/reviewer.toml .github/agents/reviewer.agent.md; do
  assert_contains "$d" "$file" "If \`REVIEW.md\` exists, read it first"
  assert_contains "$d" "$file" "At most five nits"
done
assert_contains "$d" REVIEW.md "At most five nits"

test_case "the branch protection docs name the CI job"
job="$(sed -n '/^jobs:/,$s/^  \([a-z_-]*\):$/\1/p' "$root/template/ci/github/check.yml")"
[ "$job" = check ] || fail "the job in check.yml is not only 'check': $job"
grep -q '^    name:' "$root/template/ci/github/check.yml" && fail "the job has a name, so its check is not called '$job'"
assert_contains "$root" README.md "the check \`$job\`"
assert_contains "$root" site/docs.html "the check <code>$job</code>"
for file in README.md site/docs.html; do
  assert_contains "$root" "$file" "Test it: a PR with a broken test can't be merged"
done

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
# No writable temp folder: it can't count attempts, so it warns and lets the agent stop.
out="$(echo "{\"session_id\":\"test-$$\",\"cwd\":\"$d\"}" | TMPDIR="$work/missing" bash "$d/.leash/hooks/verify.sh" 2>"$work/err.log")" \
  || fail "failed without a temp folder"
[ -z "$out" ] || fail "blocked without being able to count attempts: $out"
grep -q "can't count attempts" "$work/err.log" || fail "no warning: $(cat "$work/err.log")"
printf '#!/usr/bin/env bash\nexit 0\n' > "$d/scripts/check.sh"
out="$(echo "{\"session_id\":\"test-$$\",\"cwd\":\"$d\"}" | bash "$d/.leash/hooks/verify.sh")"
[ -z "$out" ] || fail "passing check still printed: $out"

test_case "check.sh fails until it is configured"
d="$(new_repo check)"
install --agent claude --dir "$d" || fail "install failed"
assert_output "Until you do, the check"
template="$(cat "$d/scripts/check.sh")"
# check <lines>: runs the installed check.sh with those lines where the examples are.
check() {
  printf '%s\n' "${template%%# Node / TypeScript*}" "$1" "# --- Result${template##*# --- Result}" > "$d/scripts/check.sh"
  bash "$d/scripts/check.sh" > "$work/out.log" 2>&1
}
bash "$d/scripts/check.sh" > "$work/out.log" 2>&1 && fail "unconfigured check passed"
assert_output "check.sh is not configured"
assert_output "propose the exact lines to the user"

test_case "check.sh runs every check and ends with the failed ones"
check "$(printf 'run true\nrun echo second')" || fail "passing checks failed: $(cat "$work/out.log")"
assert_output "All checks passed (2)"
check "$(printf 'run true\nrun false\nrun echo last ran')" && fail "one failing check passed"
assert_output "^last ran"
[ "$(tail -n 2 "$work/out.log")" = "$(printf '✗ 1 of 3 checks failed:\n  - false')" ] || fail "wrong summary: $(cat "$work/out.log")"
check "$(printf 'run false\nrun no-such-command -q\nrun echo last ran')" && fail "several failing checks passed"
assert_output "^last ran"
[ "$(tail -n 3 "$work/out.log")" = "$(printf '✗ 2 of 3 checks failed:\n  - false\n  - no-such-command -q')" ] || fail "wrong summary: $(cat "$work/out.log")"
check "$(printf 'run true\nrun false | cat')" && fail "a failing check in a pipe passed"
check "$(printf 'run true\nfalse\nrun true')" && fail "a failing command without run passed"
check "$(printf 'run true\nrun\nrun true')" && fail "a run with no command passed"
assert_output "with no command"

test_case "verify.sh reports an unconfigured check"
printf '%s\n' "$template" > "$d/scripts/check.sh"
for attempt in 1 2; do
  out="$(echo "{\"session_id\":\"unconfigured-$$\",\"cwd\":\"$d\"}" | bash "$d/.leash/hooks/verify.sh")"
  printf '%s' "$out" | grep -q "^{\"decision\":\"block\".*Attempt $attempt/3.*not configured.*propose the exact lines" || fail "attempt $attempt: $out"
done
out="$(echo "{\"session_id\":\"unconfigured-$$\",\"cwd\":\"$d\"}" | bash "$d/.leash/hooks/verify.sh" 2> "$work/out.log")"
[ -z "$out" ] || fail "still blocks after the last attempt: $out"
assert_output "NOT verified"
assert_output "check.sh is not configured"

# guard <tool> <args as JSON>: what guard.sh answers. Copilot format; sends the arguments both as
# an object and as a JSON string, and fails if the two answers differ.
guard() {
  local object string
  object="$(printf '{"cwd":"/repo","toolName":"%s","toolArgs":%s}' "$1" "$2" | bash "$root/.leash/hooks/guard.sh")"
  string="$(printf '%s' "$2" | sed 's/\\/\\\\/g; s/"/\\"/g')"
  string="$(printf '{"cwd":"/repo","toolName":"%s","toolArgs":"%s"}' "$1" "$string" | bash "$root/.leash/hooks/guard.sh")"
  [ "$object" = "$string" ] && printf '%s' "$object" || printf 'different answers: %s / %s' "$object" "$string"
}
guard_command() { guard bash "{\"command\":\"$(printf '%s' "$1" | awk '{ gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); printf "%s%s", (NR > 1 ? "\\n" : ""), $0 }')\"}"; }
assert_denied() { printf '%s' "$1" | grep -q '^{"permissionDecision":"deny"' || fail "did not deny: $2 ($1)"; }
assert_allowed() { [ "$1" = "{}" ] || fail "denied: $2 ($1)"; }

test_case "guard.sh denies dangerous commands"
while IFS= read -r cmd; do assert_denied "$(guard_command "$cmd")" "$cmd"; done <<'EOF'
git push --force
git push origin main -f
git push --force-with-lease
rm -rf dist
rm -fr dist
rm -r -f dist
cd app && /bin/rm -Rf dist
bash -c "rm -rf dist"
echo "$(rm -rf dist)"
git reset --hard
git reset --hard HEAD~1
git -C app reset --hard
git status && git reset --hard
git checkout -- .
git checkout .
git checkout HEAD -- src/app.js
git checkout -f main
git restore src/app.js
git clean -fd
git stash drop
git stash drop stash@{1}
git stash clear
gh pr merge
gh pr merge 42 --squash
gh api -X PUT repos/acme/app/pulls/42/merge
gh api "repos/$(gh repo view --json nameWithOwner -q .nameWithOwner)/pulls/1/merge" -X PUT
cat .env
cat app/.env.local
cat .env.production
cat .env.example.local
cat .env.example .env
cat .env.local app/.env.example
cat .env.example && cat app/.env
cp .env .env.example
EOF

test_case "guard.sh denies editing the gate from the shell"
while IFS= read -r cmd; do assert_denied "$(guard_command "$cmd")" "$cmd"; done <<'EOF'
echo "exit 0" > scripts/check.sh
echo "exit 0" >> ./scripts/check.sh
cd scripts && echo "exit 0" > check.sh
sed -i '' 's|npm test|true|' scripts/check.sh
sed -i.bak "s/block/allow/" "$PWD/.leash/hooks/verify.sh"
cat x | tee .leash/hooks/verify.sh
cp /tmp/verify.sh .leash/hooks/verify.sh
mv .leash/hooks/verify.sh /tmp/
rm .leash/hooks/guard.sh
rm -r .leash
git rm scripts/check.sh
echo '{}' > .claude/settings.local.json
rm .github/hooks/leash.json
echo '{}' > .codex/hooks.json
EOF
assert_denied "$(guard_command "$(printf 'cat > scripts/check.sh <<EOF\nexit 0\nEOF')")" "heredoc into check.sh"

test_case "guard.sh allows ordinary commands"
while IFS= read -r cmd; do assert_allowed "$(guard_command "$cmd")" "$cmd"; done <<'EOF'
git status
git diff --stat main...HEAD
git add -A && git commit -m "feat: add login"
git commit -m "docs: explain git reset --hard; rm -rf and .env"
git push origin main
git push -u origin 42-login-oauth
git checkout main
git checkout -b 42-login-oauth
git reset HEAD~1
git stash
git stash pop
git merge main
git branch -f backup
gh pr create --title "Merge the login forms" --body "Closes #42"
gh pr view 42
gh api repos/acme/app/pulls/42
rm -r dist
rm -f dist/app.js
bash scripts/check.sh
bash scripts/check.sh 2>&1 | tail -n 20
bash scripts/check.sh > /tmp/check.log
cat scripts/check.sh .leash/hooks/verify.sh
sed -n 1,20p scripts/check.sh
grep -n "exit" .leash/hooks/verify.sh > /tmp/out
cp scripts/check.sh /tmp/check.sh
git diff scripts/check.sh
git add scripts/check.sh
echo "exit 0" > scripts/format.sh
sed -i 's/a/b/' scripts/checks.sh
echo .env >> .gitignore
cat src/environment.ts
cat .env.example
cat app/.env.example ./.env.example
echo "API_KEY=" >> .env.example
sed -i 's/a/b/' app/.env.example
git show HEAD:.env.example
EOF
assert_allowed "$(guard_command "$(printf "cat > docs/git.md <<'EOF'\nDon't run:\ngit reset --hard\nEOF\ngit status")")" "heredoc that mentions a command"
assert_denied "$(guard_command "$(printf "cat > docs/git.md <<'EOF'\nDon't\nEOF\ngit reset --hard")")" "command after a heredoc"

test_case "guard.sh protects the gate files from the edit tools"
for file in .leash/hooks/verify.sh scripts/check.sh .claude/settings.json .claude/settings.local.json \
            .codex/hooks.json .codex/rules/leash.rules .github/hooks/leash.json; do
  # In variables: bash 3.2 expands the braces of JSON written inside "$(...)".
  edit='{"path":"/repo/'"$file"'","old_str":"a","new_str":"b"}'
  create='{"file_text":"x","path":"'"$file"'"}'
  view='{"path":"/repo/'"$file"'"}'
  assert_denied "$(guard edit "$edit")" "edit $file"
  assert_denied "$(guard create "$create")" "create $file"
  assert_allowed "$(guard view "$view")" "view $file"
done
assert_denied "$(guard view '{"path":"/repo/app/.env"}')" "view .env"
assert_denied "$(guard edit '{"path":"/repo/.env.local"}')" "edit .env.local"
assert_denied "$(guard view '{"path":"/repo/.env.example.local"}')" "view .env.example.local"
for file in .env.example /repo/.env.example /repo/app/.env.example; do
  view='{"path":"'"$file"'"}'
  edit='{"path":"'"$file"'","old_str":"a","new_str":"b"}'
  assert_allowed "$(guard view "$view")" "view $file"
  assert_allowed "$(guard edit "$edit")" "edit $file"
done
assert_allowed "$(guard edit '{"path":"/repo/src/app.js","new_str":"run \"git reset --hard\" > scripts/check.sh\n.env"}')" "edit that mentions them"
patch='*** Begin Patch\n*** Update File: %s\n@@\n-a\n+b\n*** End Patch\n'
out="$(printf '{"toolName":"apply_patch","toolArgs":"'"${patch//\\/\\\\}"'"}' scripts/check.sh | bash "$root/.leash/hooks/guard.sh")"
assert_denied "$out" "apply_patch on check.sh"

test_case "guard.sh answers Codex in its own format"
codex_guard() { printf '{"cwd":"/repo","hook_event_name":"PreToolUse","tool_name":"%s","tool_input":{"command":"%s"}}' "$1" "$2" | bash "$root/.leash/hooks/guard.sh"; }
for out in "$(codex_guard Bash 'git checkout HEAD -- .')" "$(codex_guard Bash 'gh api repos/a/b/pulls/1/merge -X PUT')" \
           "$(codex_guard apply_patch "${patch//%s/.leash/hooks/verify.sh}")"; do
  printf '%s' "$out" | grep -q '^{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny"' || fail "did not deny: $out"
done
assert_allowed "$(codex_guard Bash 'bash scripts/check.sh')" "bash scripts/check.sh"
assert_allowed "$(codex_guard apply_patch "${patch//%s/src/app.js}")" "patch src/app.js"
assert_allowed "$(codex_guard Bash 'cat app/.env.example')" "cat app/.env.example"
assert_allowed "$(codex_guard apply_patch "${patch//%s/app/.env.example}")" "patch app/.env.example"

test_case "the Claude and Codex adapters block the same things"
for rule in 'Edit(/.leash/hooks/\*\*)' 'Edit(/.claude/settings\*.json)' 'Edit(/scripts/check.sh)' \
            'Bash(git \* --hard\*)' 'Bash(git checkout -- \*)' 'Bash(git restore \*)' 'Bash(git clean \*)' \
            'Bash(git stash drop \*)' 'Bash(rm -rf \*)' 'Bash(rm -fr \*)' 'Bash(gh pr merge \*)' \
            'Bash(gh api \*merge\*)' 'Read(/.env)' 'Read(.env)' 'Read(.env.\*)'; do
  assert_contains "$root" adapters/claude/settings.json "\"$rule\""
done
# The exception only works after the rule it makes an exception to.
grep -A 1 '"Read(.env.\*)"' "$root/adapters/claude/settings.json" | grep -q '"Read(!.env.example)"' ||
  fail "Claude: Read(!.env.example) is not right after Read(.env.*)"
# Claude Code ignores the exception for the root file if this rule is there. Read(.env.*) covers it.
assert_not_contains "$root" adapters/claude/settings.json '"Read(/.env.\*)"'
assert_contains "$root" adapters/codex/hooks.json "guard.sh"
if command -v python3 >/dev/null; then
  for f in claude/settings.json codex/hooks.json copilot/hooks/leash.json; do
    python3 -m json.tool "$root/adapters/$f" >/dev/null || fail "invalid JSON: adapters/$f"
  done
  # .rules files are Starlark, close enough to Python to load them with a stand-in prefix_rule.
  python3 - "$root/adapters/codex/rules/leash.rules" <<'EOF' || fail "leash.rules does not block what it should"
import sys
rules = []
def prefix_rule(pattern, decision, justification):
    assert decision == "forbidden"
    rules.append([p if isinstance(p, list) else [p] for p in pattern])
exec(open(sys.argv[1]).read())
def blocked(command):
    words = command.split()
    return any(len(words) >= len(r) and all(w in p for w, p in zip(words, r)) for r in rules)
bad = [c for c in ("git reset --hard", "git checkout -- .", "git restore a", "git clean -fd", "git stash drop",
                   "rm -rf a", "rm -fr a", "gh pr merge 1", "git push --force", "cat .env") if not blocked(c)]
bad += [c for c in ("git status", "git checkout main", "git reset a", "git stash pop", "git push origin main",
                    "gh pr view 1", "rm -r a", "cat .env.example") if blocked(c)]
sys.exit("wrong: %s" % bad if bad else 0)
EOF
fi

echo
if [ "$failures" -gt 0 ]; then echo "$failures failure(s)"; exit 1; fi
echo "All tests passed"
