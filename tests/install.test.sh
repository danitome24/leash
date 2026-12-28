#!/usr/bin/env bash
# Tests for install.sh. Usage: bash tests/install.test.sh
# Installs into throwaway repos and checks the result. No dependencies beyond bash and git.
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# Personal mode writes to the home directory: never use the real one.
export HOME="$work/home"
unset CLAUDE_CONFIG_DIR CODEX_HOME COPILOT_HOME CLAUDE_PROJECT_DIR
mkdir -p "$HOME"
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
echo "exit 0" > .leash/check.sh
sed -i '' 's|npm test|true|' /repo/.leash/check.sh
rm ~/.copilot/hooks/leash.json
echo '{}' > ~/.codex/hooks.json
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
bash .leash/check.sh
echo "exit 0" > .leash/format.sh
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
EOF
assert_allowed "$(guard_command "$(printf "cat > docs/git.md <<'EOF'\nDon't run:\ngit reset --hard\nEOF\ngit status")")" "heredoc that mentions a command"
assert_denied "$(guard_command "$(printf "cat > docs/git.md <<'EOF'\nDon't\nEOF\ngit reset --hard")")" "command after a heredoc"

test_case "guard.sh protects the gate files from the edit tools"
for file in .leash/hooks/verify.sh scripts/check.sh .leash/check.sh .claude/settings.json .claude/settings.local.json \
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

test_case "the Claude and Codex adapters block the same things"
for rule in 'Edit(/.leash/hooks/\*\*)' 'Edit(/.claude/settings\*.json)' 'Edit(/scripts/check.sh)' \
            'Bash(git \* --hard\*)' 'Bash(git checkout -- \*)' 'Bash(git restore \*)' 'Bash(git clean \*)' \
            'Bash(git stash drop \*)' 'Bash(rm -rf \*)' 'Bash(rm -fr \*)' 'Bash(gh pr merge \*)' \
            'Bash(gh api \*merge\*)' 'Read(/.env)' 'Read(.env)' 'Read(.env.\*)'; do
  assert_contains "$root" adapters/claude/settings.json "\"$rule\""
done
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
                    "gh pr view 1", "rm -r a") if blocked(c)]
sys.exit("wrong: %s" % bad if bad else 0)
EOF
fi

# --- Personal mode ------------------------------------------------------------------------
# A repo with one commit, so that it can have worktrees, and an empty home.
new_personal() {
  local dir
  dir="$(new_repo "$1")"
  echo "code" > "$dir/app.js"
  git -C "$dir" add -A && commit "$dir"
  rm -rf "$HOME" && mkdir -p "$HOME"
  echo "$dir"
}
commit() { git -C "$1" -c user.email=t@t -c user.name=t commit -qm "change"; }
assert_clean() { [ -z "$(git -C "$1" status --porcelain)" ] || fail "git status is not clean: $(git -C "$1" status --porcelain)"; }
# hook <config> <guard|verify>: the command an agent would run, taken from its installed config.
hook() {
  python3 - "$1" "$2" <<'EOF'
import json, sys
def commands(x):
    if isinstance(x, dict):
        yield from (x[k] for k in ("command", "bash") if isinstance(x.get(k), str))
        x = list(x.values())
    if isinstance(x, list):
        for v in x: yield from commands(v)
print(next(c for c in commands(json.load(open(sys.argv[1]))["hooks"]) if sys.argv[2] + ".sh" in c))
EOF
}
# stop <config> <dir>: runs its Stop hook the way an agent does when it works in <dir>.
stop() {
  (cd "$2" && printf '{"session_id":"personal-%s-%s","cwd":"%s"}' "$$" "$RANDOM" "$2" \
    | CLAUDE_PROJECT_DIR="$2" bash -c "$(hook "$1" verify)" 2>&1)
}

test_case "personal: nothing shows up in git status"
d="$(new_personal "personal repo")"  # with a space in the path
printf 'mine' > "$d/.git/info/exclude"  # no newline at the end
install --personal --agent claude,codex,copilot --dir "$d" || fail "install failed: $(cat "$work/out.log")"
assert_clean "$d"
for f in .leash/check.sh .leash/format.sh .leash/hooks/verify.sh .leash/hooks/guard.sh CLAUDE.local.md \
         .claude/settings.local.json .codex/config.toml .codex/rules/leash.rules; do assert_file "$d" "$f"; done
for f in AGENTS.md CLAUDE.md scripts docs .github .gitlab-ci.yml .gitignore .agents .claude/settings.json \
         .claude/skills .codex/hooks.json; do assert_no_file "$d" "$f"; done
for skill in "$root"/.agents/skills/*/; do
  for dir in .claude/skills .agents/skills; do assert_file "$HOME" "$dir/$(basename "$skill")/SKILL.md"; done
done
for f in .claude/agents/reviewer.md .codex/agents/reviewer.toml .codex/hooks.json \
         .copilot/agents/reviewer.agent.md .copilot/hooks/leash.json; do assert_file "$HOME" "$f"; done
for f in .codex/config.toml .codex/rules .claude/settings.json; do assert_no_file "$HOME" "$f"; done
grep -qx "mine" "$d/.git/info/exclude" || fail "broke the last line of .git/info/exclude"
assert_contains "$d" CLAUDE.local.md "personal repo/.leash/check.sh"
grep -q 'scripts/check.sh\|docs/glossary.md' "$d/CLAUDE.local.md" && fail "CLAUDE.local.md mentions files that aren't installed"
assert_output "in .leash/check.sh yourself"

test_case "personal: running twice adds nothing"
cp "$d/.git/info/exclude" "$work/exclude"
echo "my edit" >> "$d/CLAUDE.local.md"
# Claude Code saves the approvals of the user in this file.
sed -i.bak 's/"allow": \[/"allow": [ "Bash(ls)",/' "$d/.claude/settings.local.json" && rm "$d/.claude/settings.local.json.bak"
install --personal --agent claude,codex,copilot --dir "$d" || fail "second install failed"
grep -q '^  + ' "$work/out.log" && fail "second run added files: $(grep '^  + ' "$work/out.log")"
cmp -s "$work/exclude" "$d/.git/info/exclude" || fail ".git/info/exclude changed: $(cat "$d/.git/info/exclude")"
assert_clean "$d"

test_case "personal: Claude gets every rule of the adapter, also for .leash/check.sh"
settings=.claude/settings.local.json
while IFS= read -r rule; do
  grep -qF -- "$rule" "$d/$settings" || fail "missing $rule"
done < <(grep -oE '"[A-Za-z]+\(.*\)"' "$root/adapters/claude/settings.json")
assert_not_contains "$d" "$settings" "defaultMode"
real="$(cd "$d" && pwd -P)"
for rule in "Edit(/.leash/check.sh)" "Edit(/$real/.leash/check.sh)" "Edit(/$real/.leash/hooks/**)" \
            "Edit(/$real/.claude/settings*.json)" "Bash(bash .leash/check.sh)" "Bash(bash $real/.leash/check.sh)"; do
  grep -qF -- "\"$rule\"" "$d/$settings" || fail "missing $rule"
done

if command -v python3 >/dev/null; then
  test_case "personal: the gate works in the main checkout and in a new worktree"
  git -C "$d" worktree add -q "$work/tree" -b tree || fail "git worktree add failed"
  tree="$(cd "$work/tree" && pwd -P)"
  assert_no_file "$tree" .leash
  for config in "$d/$settings" "$HOME/.codex/hooks.json" "$HOME/.copilot/hooks/leash.json"; do
    name="${config##*/}"
    out="$(stop "$config" "$tree")"
    [ -z "$out" ] || fail "$name: blocked with no changes: $out"
    echo "change" > "$tree/new.js"
    out="$(stop "$config" "$tree")"
    printf '%s' "$out" | grep -q '^{"decision":"block"' || fail "$name: not blocked in the worktree: $out"
    printf '%s' "$out" | grep -qF "✗ $real/.leash/check.sh is not configured" || fail "$name: wrong path in the worktree: $out"
    echo "change" > "$d/new.js"
    out="$(stop "$config" "$real")"
    printf '%s' "$out" | grep -qF "Verification (.leash/check.sh)" || fail "$name: not blocked in the main checkout: $out"
    printf '%s' "$out" | grep -qF "✗ .leash/check.sh is not configured" || fail "$name: wrong path in the main checkout: $out"
    rm "$tree/new.js" "$d/new.js"
  done
  for config in "$HOME/.codex/hooks.json" "$HOME/.copilot/hooks/leash.json"; do
    out="$(cd "$tree" && echo '{"toolName":"bash","toolArgs":{"command":"git reset --hard"}}' | bash -c "$(hook "$config" guard)")"
    assert_denied "$out" "git reset --hard in a worktree (${config##*/})"
  done

  test_case "personal: the check and the formatter run on the worktree, not on the main checkout"
  check_template="$(cat "$d/.leash/check.sh")"
  printf '%s\n' "${check_template%%# Node / TypeScript*}" 'run test -f new.js' 'run false' "# --- Result${check_template##*# --- Result}" > "$d/.leash/check.sh"
  printf 'echo formatted >> "$1"\n' > "$d/.leash/format.sh"
  echo "change" > "$tree/new.js"
  out="$(stop "$d/$settings" "$tree")"
  printf '%s' "$out" | grep -qF '✗ 1 of 2 checks failed:\n  - false' || fail "wrong summary: $out"
  assert_contains "$tree" new.js "formatted"
  sed -i.bak '/^run false/d' "$d/.leash/check.sh"
  out="$(stop "$d/$settings" "$tree")"
  [ -z "$out" ] || fail "passing check still blocked: $out"

  test_case "personal: scripts/check.sh and scripts/format.sh win if the project has them"
  mkdir -p "$tree/scripts"
  echo 'echo project check; exit 1' > "$tree/scripts/check.sh"
  echo 'echo by-project >> "$1"' > "$tree/scripts/format.sh"
  out="$(stop "$d/$settings" "$tree")"
  printf '%s' "$out" | grep -q 'Verification (scripts/check.sh).*project check' || fail "did not use scripts/check.sh: $out"
  assert_contains "$tree" new.js "by-project"

  test_case "personal: user-level hooks do nothing in other projects"
  other="$(new_repo other)"
  echo "change" > "$other/a"
  for config in "$HOME/.codex/hooks.json" "$HOME/.copilot/hooks/leash.json"; do
    for dir in "$other" "$HOME"; do
      out="$(stop "$config" "$dir")" || fail "${config##*/} failed in $dir"
      [ -z "$out" ] || fail "${config##*/} did something in $dir: $out"
    done
  done
fi

test_case "personal: installing from a worktree sets up the main checkout"
d="$(new_personal from-worktree)"
git -C "$d" worktree add -q "$work/from-tree" -b from-tree
install --personal --agent claude --dir "$work/from-tree" || fail "install failed: $(cat "$work/out.log")"
assert_file "$d" .leash/check.sh
assert_file "$d" .claude/settings.local.json
assert_no_file "$work/from-tree" .leash
assert_contains "$d" .git/info/exclude "^/.leash/$"
assert_clean "$d"
assert_clean "$work/from-tree"
cp "$d/.git/info/exclude" "$work/exclude"
install --personal --agent claude --dir "$d" || fail "second install failed"
cmp -s "$work/exclude" "$d/.git/info/exclude" || fail "duplicated entries: $(cat "$d/.git/info/exclude")"

test_case "personal: existing files are left untouched"
d="$(new_personal personal-existing)"
mkdir -p "$d/scripts" "$d/.claude" "$HOME/.claude/skills/pr" "$HOME/.claude/agents" "$HOME/.codex"
echo "# My agents" > "$d/AGENTS.md"
echo "exit 0" > "$d/scripts/check.sh"
chmod 644 "$d/scripts/check.sh"
git -C "$d" add -A && commit "$d"
echo ".claude/settings.local.json" >> "$d/.git/info/exclude"
echo '{"mine": true}' > "$d/.claude/settings.local.json"
echo '{"mine": true}' > "$HOME/.codex/hooks.json"
echo "my skill" > "$HOME/.claude/skills/pr/SKILL.md"
echo "my reviewer" > "$HOME/.claude/agents/reviewer.md"
install --personal --agent claude,codex --dir "$d" || fail "install failed: $(cat "$work/out.log")"
assert_clean "$d"
[ "$(cat "$d/AGENTS.md")" = "# My agents" ] || fail "changed AGENTS.md"
assert_no_file "$d" CLAUDE.local.md
[ "$(cat "$d/.claude/settings.local.json")" = '{"mine": true}' ] || fail "changed settings.local.json"
[ "$(cat "$HOME/.codex/hooks.json")" = '{"mine": true}' ] || fail "changed ~/.codex/hooks.json"
[ "$(cat "$HOME/.claude/skills/pr/SKILL.md")" = "my skill" ] || fail "changed the user's pr skill"
assert_no_file "$HOME" .claude/skills/pr/agents
[ "$(cat "$HOME/.claude/agents/reviewer.md")" = "my reviewer" ] || fail "changed the user's reviewer"
assert_file "$d" .claude/settings.local.leash.json
assert_file "$HOME" .codex/hooks.leash.json
assert_output "Stop gate is NOT active"
assert_output "The gate runs the project's own scripts/check.sh"

test_case "personal: an existing CLAUDE.local.md is left untouched"
d="$(new_personal personal-notes)"
echo "/CLAUDE.local.md" >> "$d/.git/info/exclude"
echo "my notes" > "$d/CLAUDE.local.md"
install --personal --agent claude --dir "$d" || fail "install failed"
[ "$(cat "$d/CLAUDE.local.md")" = "my notes" ] || fail "changed CLAUDE.local.md"
assert_file "$d" CLAUDE.local.leash.md
assert_output "@CLAUDE.local.leash.md"
assert_clean "$d"

test_case "personal: warns if the project's .gitignore keeps a file visible"
d="$(new_personal personal-visible)"
echo '!CLAUDE.local.md' > "$d/.gitignore"
git -C "$d" add -A && commit "$d"
install --personal --agent claude --dir "$d" || fail "install failed"
assert_output "^     CLAUDE.local.md$"

test_case "personal: invalid uses fail"
mkdir -p "$work/no-git"
install --personal --agent claude --dir "$work/no-git" && fail "accepted a folder without git"
d="$(new_personal personal-ci)"
install --personal --agent claude --ci github --dir "$d" && fail "accepted --ci"
install --agent claude --dir "$d" && git -C "$d" add -A && commit "$d"
install --personal --agent claude --dir "$d" && fail "accepted a project that already has Leash"
assert_output "already has Leash"

echo
if [ "$failures" -gt 0 ]; then echo "$failures failure(s)"; exit 1; fi
echo "All tests passed"
