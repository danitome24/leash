# Personal mode (install.sh --personal). Sourced by install.sh: uses its helpers and $src, $dest.
#
# Everything inside the repo goes in the main checkout and is hidden with .git/info/exclude. Git
# doesn't copy untracked files to a new worktree, so the hooks look for .leash/ there instead.
# shellcheck shell=bash

[ -z "$ci" ] || [ "$ci" = "none" ] || die "--personal doesn't install CI: remove --ci"
here="$(git -C "$dest" rev-parse --show-toplevel 2>/dev/null)" || die "--personal needs a git repository"
git_dir="$(cd "$here" && cd "$(git rev-parse --git-dir)" && pwd -P)"
common_dir="$(cd "$here" && cd "$(git rev-parse --git-common-dir)" && pwd -P)"
if [ "$git_dir" = "$common_dir" ]; then
  dest="$here"
else
  dest="${common_dir%/.git}"
  [ "$dest" != "$common_dir" ] && [ -d "$dest" ] || die "--personal needs a main checkout, and this worktree has none"
fi
dest="$(cd "$dest" && pwd -P)"
exclude="$common_dir/info/exclude"
[ -z "$(git -C "$dest" ls-files -- .leash)" ] || die "this project already has Leash installed for everyone"

claude_home="${CLAUDE_CONFIG_DIR:-~/.claude}"
codex_home="${CODEX_HOME:-~/.codex}"
copilot_home="${COPILOT_HOME:-~/.copilot}"
echo "Personal mode: repo files go in $dest, hidden with .git/info/exclude"
echo

gen="$(mktemp -d)"
trap 'rm -rf "${tmp:-}" "$gen"' EXIT

# --- What changes in the adapters and templates -------------------------------------------
json_text() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
sed_text() { sed 's/[\\&#]/\\&/g'; }

# Hook config whose commands run the hook of the project's personal Leash, from any worktree, and
# do nothing in other projects. The main checkout comes first in "git worktree list", except in a
# submodule: hence the second folder. $1 = adapter file.
personal_hooks() {
  # shellcheck disable=SC2016
  local find_leash='cd "${CLAUDE_PROJECT_DIR:-.}"; for d in "$(git worktree list --porcelain 2>/dev/null | sed -n "1s/^worktree //p")" "$(git rev-parse --show-toplevel 2>/dev/null)"; do if [ -f "$d/.leash/check.sh" ]; then exec bash "$d/.leash/hooks/HOOK.sh"; fi; done'
  local command
  command="$(json_text "$find_leash" | sed_text | sed 's/HOOK/\\1/')"
  sed -E "s#\"bash [^,]*\.leash/hooks/([A-Za-z0-9_-]+)\.sh\"#\"$command\"#" "$1"
}

# Claude's rules, plus the same ones for .leash/check.sh and .leash/format.sh. "/path" means the
# folder where the session starts, which can be a worktree, so each rule is repeated with the
# absolute path of the main checkout, where the gate is.
personal_rules() {
  root="$(json_text "$dest")" awk '
    BEGIN { root = ENVIRON["root"] }
    function put_before(at, s, text) { return substr(s, 1, at - 1) text substr(s, at) }
    function rule(s) { sub(/,?[ \t]*$/, ",", s); print s }
    function with_root(s,   at) {
      if (match(s, /"[A-Za-z]+\(\/[^\/]/)) rule(put_before(RSTART + RLENGTH - 2, s, "/" root))
      else if (at = index(s, "(bash .leash/")) rule(put_before(at + 6, s, root "/"))
    }
    /^[ \t]*"[A-Za-z]+\(.*\)",?[ \t]*$/ {
      if ($0 ~ /[ \/]scripts\/(check|format)\.sh/) {
        own = $0; sub(/scripts\//, ".leash/", own)
        rule(own); with_root(own)
      }
      if ($0 !~ /\(bash /) with_root($0)
    }
    { print }'
}

# check.sh and format.sh. They live in the main checkout but verify the current worktree.
personal_script() {
  # shellcheck disable=SC2016
  sed -e 's#^cd "$(dirname "$0")/\.\."#cd "$(git rev-parse --show-toplevel)"#' \
      -e '/^#/s#scripts/#.leash/#g' -e '/^#/!s#scripts/\([a-z]*\.sh\)#$0#g' "$1"
}

# AGENTS.md without the docs/ index, because docs/ isn't installed.
personal_instructions() {
  local check="scripts/check.sh"
  [ -f "$dest/scripts/check.sh" ] || check="$dest/.leash/check.sh"
  case "$check" in *[!A-Za-z0-9_./-]*) check="\"$check\"" ;; esac
  awk '/^## / { skip = /^## Documentation/ } /^- `docs\// { item = 1; next }
       item && /^[ \t]+[^ \t]/ { next } { item = 0 } !skip' "$src/template/AGENTS.md" \
    | sed -e "1s/.*/# CLAUDE.local.md (Leash, personal mode)/" \
          -e "s#scripts/check\.sh#$(printf '%s' "$check" | sed_text)#g"
}

personal_skill() {
  cat "$1"
  cat <<'NOTE'

If this project has no `AGENTS.md`, its instructions are in `CLAUDE.local.md`. If it has no
`scripts/check.sh`, the check is `.leash/check.sh` in the main checkout (the first path in
`git worktree list`): run it from the current worktree. Both are personal files: don't mention
them in commits or PRs.
NOTE
}

# Copy each skill to $1. A skill that already exists is left whole, not mixed with ours.
put_skills() {
  local skill file rel
  for skill in "$src/.agents/skills"/*/; do
    skill="${skill%/}"
    rel="$1/$(basename "$skill")"
    if [ -e "$(target_of "$rel")" ] || [ -L "$(target_of "$rel")" ]; then skipped+=("$rel"); continue; fi
    while IFS= read -r -d '' file; do
      case "$file" in
        "$skill/SKILL.md") put_content "$rel/SKILL.md" < <(personal_skill "$file") ;;
        *) put "$file" "$rel/${file#"$skill"/}" ;;
      esac
    done < <(find "$skill" -type f -print0 | sort -z)
  done
}

# Like put_config, but a file that already runs the Leash gate counts as merged: agents add their
# own settings to these files.
put_personal_config() {
  if grep -q '\.leash/hooks/' "$(target_of "$2")" 2>/dev/null; then skipped+=("$2"); else put_config "$1" "$2"; fi
}

# --- Install ------------------------------------------------------------------------------
put_tree "$src/.leash/hooks" ".leash/hooks"
for script in check format; do
  put_content ".leash/$script.sh" < <(personal_script "$src/template/scripts/$script.sh")
done
chmod +x "$dest/.leash/"*.sh "$dest/.leash/hooks/"*.sh

own_instructions=""
if has_agent claude; then
  personal_hooks "$src/adapters/claude/settings.json" | personal_rules > "$gen/claude.json"
  put_personal_config "$gen/claude.json" ".claude/settings.local.json"
  hide ".claude/worktrees/"  # where claude --worktree puts them
  put_skills "$claude_home/skills"
  put_content "$claude_home/agents/reviewer.md" < <(reviewer_markdown "Read, Grep, Glob, Bash")

  # With an AGENTS.md, a CLAUDE.local.md would stop Claude Code from reading it.
  if [ -e "$dest/AGENTS.md" ] || [ -L "$dest/AGENTS.md" ]; then
    skipped+=("AGENTS.md")
  elif [ -e "$dest/CLAUDE.local.md" ] && ! grep -qi leash "$dest/CLAUDE.local.md"; then
    skipped+=("CLAUDE.local.md")
    put_content "CLAUDE.local.leash.md" < <(personal_instructions)
    own_instructions=1
  else
    put_content "CLAUDE.local.md" < <(personal_instructions)
  fi
fi

if has_agent codex || has_agent copilot; then put_skills "~/.agents/skills"; fi

if has_agent copilot; then
  personal_hooks "$src/adapters/copilot/hooks/leash.json" > "$gen/copilot.json"
  put "$gen/copilot.json" "$copilot_home/hooks/leash.json"
  put_content "$copilot_home/agents/reviewer.agent.md" < <(reviewer_markdown "['read', 'search', 'execute']")
fi

if has_agent codex; then
  personal_hooks "$src/adapters/codex/hooks.json" > "$gen/codex.json"
  put_personal_config "$gen/codex.json" "$codex_home/hooks.json"
  put_content "$codex_home/agents/reviewer.toml" < <(reviewer_toml)
  # At user level these two would change every project.
  put "$src/adapters/codex/config.toml" ".codex/config.toml"
  put_tree "$src/adapters/codex/rules" ".codex/rules"
fi

report

# A rule like "!.claude/" in the project's .gitignore wins over .git/info/exclude.
visible="$(for rel in ${added[@]+"${added[@]}"}; do
  case "$rel" in ("~/"*|/*) ;; (*) git -C "$dest" ls-files --others --exclude-standard -- "$rel" ;; esac
done)"
if [ -n "$visible" ]; then
  echo
  echo "⚠️  The project's .gitignore keeps these files visible in git status. Don't commit them:"
  printf '%s\n' "$visible" | sed 's/^/     /'
fi

echo
echo "Next steps:"
if [ -f "$dest/scripts/check.sh" ]; then
  echo "  1. The gate runs the project's own scripts/check.sh. .leash/check.sh is only used in"
  echo "     branches that don't have it."
else
  echo "  1. Put your test, typecheck and lint commands in .leash/check.sh yourself (the agent"
  echo "     can't edit it), and your formatter in .leash/format.sh. Until you do, the check"
  echo "     fails and the Stop gate blocks the agent."
fi
if [ -n "$own_instructions" ]; then
  echo "  2. You already had a CLAUDE.local.md. Add this line to it: @CLAUDE.local.leash.md"
  echo "     and fill in CLAUDE.local.leash.md."
elif has_agent claude && [ -e "$dest/CLAUDE.local.md" ]; then
  echo "  2. Fill in CLAUDE.local.md: what the project is and its commands."
else
  echo "  2. The project's instructions are left as they are."
fi
echo "  3. Sign in to the GitHub CLI (gh auth login): the pr and review skills use it."
if has_agent codex; then
  echo "  4. Open codex in the project, trust it, and approve the Leash hooks with /hooks. They're"
  echo "     in $codex_home, and only act in projects with a personal Leash."
fi
