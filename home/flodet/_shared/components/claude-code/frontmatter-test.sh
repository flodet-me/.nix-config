# shellcheck shell=bash
# Claude Code's agents and skills: the frontmatter must parse as YAML (a plain
# description with `: ` in it does not); an agent's preloaded `skills:` exist:
# an own skill's directory, or <plugin>:<skill> of a plugin default.nix
# declares (a missing one is dropped silently). Run by checks.scripts
# (flake.nix); needs yq-go. Writes ./mutant.
# usage: frontmatter-test.sh <claude-code component dir>
set -euo pipefail
dir="$1"

scan() {
  local f s
  for f in "$1"/{agents/*.md,skills/*/SKILL.md}; do
    sed -n '2,/^---$/p' "$f" | sed '$d' | yq -e '.name and .description' >/dev/null ||
      {
        echo "$f: frontmatter is not valid YAML with a name and a description"
        return 1
      }
  done
  for f in "$1"/agents/*.md; do
    for s in $(sed -n '2,/^---$/p' "$f" | sed '$d' | yq -r '.skills // [] | .[]'); do
      case $s in
        *:*) grep -q "\"${s%%:*}@" "$1/default.nix" ;;
        *) [ -r "$1/skills/$s/SKILL.md" ] ;;
      esac || {
        echo "$f: preloaded skill $s does not exist"
        return 1
      }
    done
  done
}

scan "$dir"
# the scan itself: a typo in a preloaded skill fails
cp -r "$dir" mutant && chmod -R u+w mutant
sed -i 's/^  - verify$/  - verfiy/' mutant/agents/implementer.md
grep -q '^  - verfiy$' mutant/agents/implementer.md
if scan mutant >/dev/null; then
  echo "scan passes a missing preloaded skill"
  exit 1
fi
