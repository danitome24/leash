#!/usr/bin/env bash
# preToolUse hook for GitHub Copilot and Codex. Blocks the same things as Claude's permissions.deny:
#   - losing uncommitted work: git reset --hard, checkout --, restore, clean, stash drop; rm -rf
#   - merging a PR: gh pr merge, gh api .../merge
#   - reading .env files
#   - editing the gate itself: .leash/hooks/, scripts/check.sh and the agents' settings and hooks
#   - editing the approved acceptance tests: tests/acceptance/
# plus force pushes, which Claude's auto mode already blocks.
# It reads the command text, so it stops mistakes, not a determined bypass (e.g. a Python script
# that writes to scripts/check.sh).
set -uo pipefail
export LC_ALL=C
input="$(tr '\n' ' ')"

deny() {
  local reason="Blocked by Leash: $1"
  case "$input" in
    *'"hook_event_name"'*)  # Codex
      printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"%s"}}\n' "$reason" ;;
    *)
      printf '{"permissionDecision":"deny","permissionDecisionReason":"%s"}\n' "$reason" ;;
  esac
  exit 0
}

# --- Read the JSON input (no jq) ------------------------------------------------------------
unescape() {
  awk '{ gsub(/\\\\/, "\001"); gsub(/\\n/, "\n"); gsub(/\\[tr]/, " "); gsub(/\\"/, "\""); gsub(/\\\//, "/")
         gsub(/\001/, "\\"); print }'
}
# Values of the string fields in $2 (a regex of names) in the JSON $1, still escaped, one per line.
strings() {
  printf '%s\n' "$1" | grep -oE "\"($2)\"[[:space:]]*:[[:space:]]*\"([^\"\\\\]|\\\\.)*\"" \
    | sed -E 's/^"[^"]*"[[:space:]]*:[[:space:]]*"//; s/"$//'
}

tool="$(strings "$input" 'toolName|tool_name' | head -n 1 | tr '[:upper:]' '[:lower:]')"
# The arguments are a JSON object, or that same object (or a raw patch) inside a JSON string.
args="$(strings "$input" 'toolArgs|tool_input' | head -n 1 | unescape)"
[ -n "$args" ] || args="$(printf '%s\n' "$input" | sed -E 's/^.*"(toolArgs|tool_input)"[[:space:]]*:[[:space:]]*\{/{/')"

# --- What a shell command does --------------------------------------------------------------
# Splits it into simple commands, respecting quotes, comments, heredocs and $(...), and prints the
# reason to block the first bad one. Quoted text stays one word, so a commit message that mentions
# "git reset --hard" is fine.
check_command() {
  awk "$@" '
    # Inside quotes, spaces and redirections are hidden so that they do not split words.
    function hide(c) { return c == " " || c == "\n" ? "\001" : c == ">" ? "\002" : c == "<" ? "\003" : c }
    function flush() { if (buf ~ /[^ ]/) check(buf); buf = "" }
    function push() { depth++; bufs[depth] = buf; quotes[depth] = q; buf = ""; q = "" }
    function pop() { flush(); buf = bufs[depth]; q = quotes[depth]; depth-- }

    function split_commands(s,   i, n, c, two, delim, line, end, dash, tick) {
      buf = ""; q = ""; depth = 0; delim = ""; tick = 0; n = length(s)
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1); two = substr(s, i, 2)
        if (q == "\047") { if (c == q) q = ""; else buf = buf hide(c); continue }
        if (c == "\\") { i++; c = substr(s, i, 1); if (c != "\n") buf = buf hide(c); continue }
        if (two == "$(") { push(); i++; continue }
        if (c == "`") { if (tick) { pop(); tick = 0 } else { push(); tick = 1 }; continue }
        if (q == "\"") { if (c == q) q = ""; else buf = buf hide(c); continue }
        if (c == "\"" || c == "\047") { q = c; continue }
        if (c == "#" && (buf == "" || buf ~ / $/)) { while (i < n && substr(s, i + 1, 1) != "\n") i++; continue }
        if (two == "<<" && substr(s, i, 3) != "<<<") {
          i += 2; dash = 0; delim = ""
          if (substr(s, i, 1) == "-") { dash = 1; i++ }
          while (substr(s, i, 1) == " ") i++
          while (i <= n && (c = substr(s, i, 1)) !~ /[ \n;&|<>()]/) { if (c !~ /["\047\\]/) delim = delim c; i++ }
          i--; continue
        }
        if (c == ">" || c == "<" || two == "&>") {
          if (two == "&>") { i++; c = ">" }
          while (substr(s, i + 1, 1) ~ /[<>|&]/) i++
          buf = buf " " c " "; continue
        }
        if (c == "\n" && delim != "") {
          flush()
          while (i < n) {  # skip the heredoc
            end = index(substr(s, i + 1), "\n")
            line = end ? substr(s, i + 1, end - 1) : substr(s, i + 1)
            i += end ? end : length(line)
            if (dash) sub(/^[ \t]+/, "", line)
            if (line == delim) break
          }
          delim = ""; continue
        }
        if (c == "(") { push(); continue }
        if (c == ")") { if (depth) pop(); else flush(); continue }
        if (c ~ /[;&|\n]/) { flush(); continue }
        buf = buf (c == "\t" ? " " : c)
      }
      while (depth) pop()
      flush()
    }

    function found(why) { if (reason == "") reason = why }
    # Remove a prefix; true if it was there.
    function strip(re) { if (match(cmd, re) && RSTART == 1) { cmd = substr(cmd, RLENGTH + 1); return 1 } return 0 }

    function path(p) {
      gsub(/\001/, " ", p)
      if (p !~ /^[\/~]/) p = dir p
      while (gsub(/\/\.?\//, "/", p)) ;
      while (match(p, /(^|\/)(\.?[^.\/][^\/]*)\/\.\.(\/|$)/))  # a/../b is b
        p = substr(p, 1, RSTART - 1) (substr(p, RSTART, 1) == "/" ? "/" : "") substr(p, RSTART + RLENGTH)
      return p
    }
    function is_gate(p) {
      p = path(p)
      return p ~ /(^|\/)\.leash(\/hooks(\/.*)?)?\/?$/ || p ~ /(^|\/)scripts\/(check\.sh|[^\/]*\*[^\/]*)$/ ||
             p ~ /(^|\/)\.claude\/settings[^\/]*\.json$/ || p ~ /(^|\/)\.github\/hooks(\/.*)?$/ ||
             p ~ /(^|\/)\.codex(\/(hooks\.json|config\.toml|rules(\/.*)?)?)?$/
    }
    function is_acceptance(p) { return path(p) ~ /(^|\/)tests\/acceptance\*?(\/.*)?$/ }
    # Why a file cannot be edited, or "" if it can.
    function locked(p) { return is_gate(p) ? gate : is_acceptance(p) ? acceptance : "" }
    function is_env(p) { return p ~ /(^|[\/@:])\.env(\.[A-Za-z0-9_-]+)*$/ }

    function check(s,   n, w, i, name, sub_, quoted, r, f, inplace, writes, last, removes, moves, end) {
      cmd = s; sub(/^ +/, "", cmd)
      # Skip what can come before the command itself.
      while (strip("^[{!] +") || strip("^(if|then|else|elif|while|until|do) +") ||
             strip("^[A-Za-z_][A-Za-z0-9_]*=[^ ]* +") ||
             strip("^(sudo|command|builtin|env|time|nohup|nice|exec|xargs)( +-[^ ]+)* +") ||
             strip("^timeout( +-[^ ]+)* +[^ ]+ +")) ;
      strip("^[^ ]*/")
      if (cmd ~ /^git /) while (sub(/^git +(-[Cc] +[^ ]+|-[^ ]+) +/, "git ", cmd)) ;
      n = split(cmd, w, / +/); if (w[n] == "") n--
      name = w[1]; sub_ = w[2]

      if (name ~ /^(ba|z|da|k)?sh$/ || name == "eval") {  # bash -c "...": look inside
        for (i = 2; i <= n; i++) if (name == "eval" || w[i] ~ /^-[a-z]*c$/) {
          quoted = cmd; sub("^[^ ]+ +(-[^ ]+ +)*", "", quoted)
          gsub(/\001/, " ", quoted); gsub(/\002/, ">", quoted); gsub(/\003/, "<", quoted)
          nested[++pending] = quoted; break
        }
      }
      if (name == "cd" && n > 1) { dir = path(w[2]); sub(/\/*$/, "/", dir) }

      if (name == "rm") {
        for (i = 2; i <= n && w[i] != "--"; i++) {
          if (w[i] ~ /^-[a-zA-Z]*[rR]/ || w[i] == "--recursive") r = 1
          if (w[i] ~ /^-[a-zA-Z]*f/ || w[i] == "--force") f = 1
        }
        if (r && f) found("rm -rf")
      }
      if (name == "git") {
        if (sub_ == "clean" || sub_ == "restore") found("git " sub_ " loses uncommitted work")
        if (sub_ == "stash" && w[3] ~ /^(drop|clear)$/) found("git stash " w[3] " loses uncommitted work")
        for (i = 3; i <= n; i++) {
          if (sub_ == "push" && w[i] ~ /^(--force.*|-[a-zA-Z]*f|\+.+)$/) found("force push")
          if (sub_ == "reset" && w[i] == "--hard") found("git reset --hard loses uncommitted work")
          if (sub_ == "checkout" && (w[i] ~ /^(\.\/?|-f|--force)$/ || (w[i] == "--" && i < n)))
            found("git checkout of files loses uncommitted work")
        }
      }
      if (cmd ~ /^gh +pr +((-R|--repo) +[^ ]+ +|--repo=[^ ]+ +)?merge( |$)/ || cmd ~ /^gh +api .*merge/)
        found("a human merges the PR")

      inplace = 0
      for (i = 2; i <= n; i++)
        if (w[i] ~ /^--in-place/ || w[i] ~ /^-[a-zA-Z0-9]*i/) inplace = 1
      # Commands that write to every path they name, and to the last one only.
      writes = name ~ /^(tee|rm|unlink|shred|mv|truncate|patch)$/ || (name == "git" && sub_ ~ /^(rm|mv|checkout)$/) ||
               (name ~ /^(sed|perl|ruby)$/ && inplace)
      last = name ~ /^(cp|ln|install|rsync)$/
      removes = name == "rm" || (name == "git" && sub_ == "rm")
      moves = name == "mv" || (name == "git" && sub_ == "mv")
      # The last argument, not counting redirections such as 2>/dev/null.
      for (end = 1; end < n && w[end + 1] !~ /^[<>]$/; end++) ;
      if (end < n && w[end] ~ /^[0-9]$/) end--
      for (i = 1; i <= n; i++) {
        if (w[i - 1] == ">" || writes || (last && i == end)) found(locked(w[i]))
        if (name == "dd" && w[i] ~ /^of=/) found(locked(substr(w[i], 4)))
        # Removing or moving all of tests/ takes the acceptance tests with it.
        if (i > 1 && (removes || (moves && i < end)) && path(w[i]) ~ /(^|\/)tests(\/\*?)?$/) found(acceptance)
        # Text that only mentions .env is fine: echo, printf and commit messages.
        if (is_env(w[i]) && (w[i - 1] ~ /^[<>]$/ || (name !~ /^(echo|printf)$/ && !(name == "git" && sub_ == "commit"))))
          found("reading .env files")
      }
    }

    { text = text (NR > 1 ? "\n" : "") $0 }
    END {
      gate = "only a human edits the gate (.leash/hooks, scripts/check.sh, agent settings). Propose the change instead"
      acceptance = "only a human edits tests/acceptance. Write the test in tests/acceptance-draft and ask the user to move it"
      if (mode == "paths") {
        n = split(text, paths, "\n")
        for (k = 1; k <= n; k++) {
          if (is_env(paths[k])) found("reading .env files")
          if (edits) found(locked(paths[k]))
        }
      } else {
        split_commands(text)
        for (k = 1; k <= pending && k <= 20; k++) split_commands(nested[k])
      }
      printf "%s", reason
    }'
}

# --- Decide ---------------------------------------------------------------------------------
case "$tool" in
  bash|powershell|shell|exec_command)
    reason="$(strings "$args" 'command|cmd' | head -n 1 | unescape | check_command)" ;;
  *)
    edits=0
    case "$tool" in *edit*|*write*|*create*|*patch*|*replace*|*insert*|*move*|*delete*) edits=1 ;; esac
    paths="$(strings "$args" 'path|file_path|filePath|source|destination' | unescape)"
    case "$tool" in *patch*)
      paths="$paths
$(printf '%s\n' "$args" | unescape | sed -nE 's/^.*\*\*\* (Add File|Update File|Delete File|Move to): *//p' | sed 's/ *$//')" ;;
    esac
    reason="$(printf '%s\n' "$paths" | check_command -v mode=paths -v edits="$edits")" ;;
esac

[ -z "$reason" ] || deny "$reason"
echo '{}'
exit 0
