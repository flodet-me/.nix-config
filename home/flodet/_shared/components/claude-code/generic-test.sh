# shellcheck shell=bash
# G-21 Generic: Claude Code's and Codex's shared rules, agents, skills and
# settings name no programming language or language tool (a project names its
# own); the word list is opencode/test.sh's `languages=`, the one exemption too
# (ux-reviewer's ```js snippets run in the browser, ADR 0011). Codex's
# AGENTS.md is scanned as generated, and must hold each rules block,
# machine.md and jail.md verbatim, and no Claude Code name. Run by
# checks.scripts (flake.nix). Writes ./dir, ./mutant and ./codex-mutant.
# usage: generic-test.sh <claude-code component dir> <generated codex AGENTS.md> <opencode/test.sh>
set -euo pipefail
src="$1" codex="$2" opencode_test="$3"

cp -r "$src" dir && chmod -R u+w dir && cp "$codex" dir/codex/AGENTS.md
languages=$(sed -n "s/^languages='\(.*\)'$/\1/p" "$opencode_test")
[ -n "$languages" ] || {
  echo "no languages= line in opencode/test.sh"
  exit 1
}
# the language names in the shared texts under $1; a missing file (or a
# glob that matches nothing) fails
scan() {
  local f
  for f in "$1"/{personal,machine,jail}.md "$1"/agents/*.md "$1"/skills/*/SKILL.md \
    "$1"/codex/AGENTS.md "$1"/settings.json; do
    [ -r "$f" ] || {
      echo "missing $f" >&2
      return 1
    }
    # shellcheck disable=SC2016 # the backticks of a Markdown fence
    if [ "$f" = "$1/agents/ux-reviewer.md" ]; then sed '/^```js$/,/^```$/d' "$f"; else cat "$f"; fi |
      grep -noiE "(^|[^[:alnum:]_])($languages)([^[:alnum:]_]|\$)" | sed "s|^|${f#"$1"/}:|" || true
  done
}
named=$(scan dir) || exit 1
[ -z "$named" ] || {
  echo "language names in the shared texts: $named"
  exit 1
}
# Codex's rules: one anchor per block, the shared facts verbatim
for anchor in '## Deciding' 'Decided by: agent' 'Ask me only about' '## Done' 'never claim success' \
  '## Data' 'migrations must be reversible' '## Code' 'warnings clean' '## Knowledge' \
  'holds everything about itself' 'Answer in the language of my message' 'never globally'; do
  grep -qF -- "$anchor" "$codex" || {
    echo "codex/AGENTS.md has no '$anchor'"
    exit 1
  }
done
for f in machine.md jail.md; do
  [[ "$(cat "$codex")" == *"$(cat "$src/$f")"* ]] || {
    echo "codex/AGENTS.md lacks $f verbatim"
    exit 1
  }
done
# Claude Code's names (case-sensitive words: AGENTS.md, "Agents may" stay legal)
claude_names() {
  grep -noE "(^|[^[:alnum:]_])(mcp__[a-z_]*|subagent_type|SendMessage|run_in_background|Agent|Skill|superpowers|consult-codex|grill-me|brainstorming|advisor|Auto memory|[.]claude/[[:alnum:]_./-]*)([^[:alnum:]_]|\$)" "$1" || true
}
names=$(claude_names "$codex")
[ -z "$names" ] || {
  echo "Claude Code names in codex/AGENTS.md: $names"
  exit 1
}
cat "$codex" >codex-mutant && echo 'Use the Agent tool with run_in_background.' >>codex-mutant
[ -n "$(claude_names codex-mutant)" ] || {
  echo "claude_names misses the Agent tool"
  exit 1
}
# each mutant line, then the names it must yield
for m in 'plan with grill-me; ask the advisor|grill-me advisor' 'read ~/.claude/skills/x/SKILL.md|.claude/'; do
  cat "$codex" >codex-mutant && echo "${m%|*}" >>codex-mutant
  found=$(claude_names codex-mutant)
  read -ra want <<<"${m#*|}"
  for n in "${want[@]}"; do
    [[ $found == *"$n"* ]] || {
      echo "claude_names misses $n in: ${m%|*}"
      exit 1
    }
  done
done
# the scan itself: a js fence is exempt in ux-reviewer.md only, a missing file fails
cp -r dir mutant
# shellcheck disable=SC2016 # the backticks of a Markdown fence
printf '\n```js\nnpm test\n```\n' >>mutant/skills/consult-codex/SKILL.md
[ -n "$(scan mutant)" ] || {
  echo "scan misses a js fence outside ux-reviewer.md"
  exit 1
}
rm mutant/jail.md
if scan mutant >/dev/null 2>&1; then
  echo "scan passes with a file missing"
  exit 1
fi
