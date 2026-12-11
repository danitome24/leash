#!/usr/bin/env bash
# Installs the agent workflow into an existing project.
# Usage: ./install.sh /path/to/project
# Never overwrites anything: if a file already exists, it's left as is and reported.
set -euo pipefail

src="$(cd "$(dirname "$0")/template" && pwd)"
dest="${1:?Usage: ./install.sh /path/to/project}"
[ -d "$dest" ] || { echo "Not found: $dest" >&2; exit 1; }
dest="$(cd "$dest" && pwd)"

skipped=()
while IFS= read -r -d '' file; do
  rel="${file#"$src"/}"
  [ "$rel" = ".gitignore.agent" ] && continue
  target="$dest/$rel"
  if [ -e "$target" ]; then
    skipped+=("$rel")
  else
    mkdir -p "$(dirname "$target")"
    cp "$file" "$target"
    echo "  + $rel"
  fi
done < <(find "$src" -type f -print0)

chmod +x "$dest/scripts/"*.sh "$dest/.claude/hooks/"*.sh 2>/dev/null || true

# .gitignore: append the block only if it's not already there.
if ! grep -q -- "--- Agent workflow ---" "$dest/.gitignore" 2>/dev/null; then
  { echo; cat "$src/.gitignore.agent"; } >> "$dest/.gitignore"
  echo "  + .gitignore (block appended)"
fi

if [ ${#skipped[@]} -gt 0 ]; then
  echo
  echo "Already existed (left untouched, merge by hand if needed):"
  printf '  = %s\n' "${skipped[@]}"
fi

cat <<'EOF'

Next steps:
  1. Fill in scripts/check.sh and scripts/format.sh with your stack's commands.
  2. Adapt AGENTS.md (or ask the agent to convert your existing AGENTS.md to this format).
  3. Delete .github/workflows/check.yml or .gitlab-ci.yml depending on where the repo lives.
  4. Authenticate the GitHub CLI (gh auth login): /pr and /review use it.
EOF
