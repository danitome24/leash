#!/usr/bin/env bash
# preToolUse hook for GitHub Copilot, which has no deny rules in a config file.
# Blocks the same things as Claude's permissions.deny and Codex's .codex/rules/leash.rules:
# force pushes, rm -rf and reading .env files.
set -uo pipefail
input="$(cat)"

deny() {
  printf '{"permissionDecision":"deny","permissionDecisionReason":"Blocked by Leash: %s"}\n' "$1"
  exit 0
}

printf '%s' "$input" | grep -Eq 'git push[^"]*(--force|[[:space:]]-f([[:space:]"\\]|$))' && deny "force push"
printf '%s' "$input" | grep -Eq 'rm[[:space:]]+-[a-zA-Z]*r[a-zA-Z]*f|rm[[:space:]]+-[a-zA-Z]*f[a-zA-Z]*r' && deny "rm -rf"
printf '%s' "$input" | grep -Eq '(^|[/"[:space:]])\.env(\.[A-Za-z0-9_-]+)?([[:space:]"\\]|$)' && deny "reading .env files"

echo '{}'
exit 0
