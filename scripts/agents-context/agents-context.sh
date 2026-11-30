# shellcheck shell=bash
# What enters Claude Code's context, in bytes and ~tokens (bytes/4), per
# enabled plugin, per session and per subagent spawn (docs/agents.md). Read-only:
# plugin hooks run in $PWD (the project: ponytail maps it) with CLAUDE_CONFIG_DIR
# in a scratch directory.
#
# usage: agents-context [--claude-dir DIR] [--session FILE]
#   --claude-dir  Claude Code's config dir (default: ~/.claude)
#   --session     a session transcript (default: the newest one of $PWD's
#                 project); its subagents/ directory gives the spawns
# Output, tab-separated: scope, item (plugins: plugin, item), bytes, ~tokens. From the nix-config
# repository root it also measures the repository's own texts (`nix eval`).

usage() {
  echo "usage: agents-context [--claude-dir DIR] [--session FILE]" >&2
  exit 2
}
claude="$HOME/.claude"
session=""
while (($#)); do
  case "$1" in
    --claude-dir) claude="${2:?}" ;;
    --session) session="${2:?}" ;;
    *) usage ;;
  esac
  shift 2
done
settings="$claude/settings.json"
[[ -r $settings ]] || {
  echo "agents-context: cannot read $settings" >&2
  exit 1
}

# row <names...> <bytes>: the names, the bytes and ~tokens, tab-separated
row() {
  local b="${*: -1}"
  printf '%s\t' "${@:1:$#-1}"
  printf '%s\t%s\n' "$b" $(((b + 3) / 4))
}
bytes() { LC_ALL=C wc -c | tr -d ' '; }

# "- name: description" from a SKILL.md or agent file's frontmatter
listed() {
  local prefix="$1" f="$2"
  sed -n '2,/^---$/p' "$f" | sed '$d' | yq -r "\"- ${prefix}\" + .name + \": \" + (.description // \"\")"
}

# The hooks run here, never in $claude or $HOME (ponytail writes ~/.config).
# ponytail nudges a status line setup once (the real dir has its flag): seed
# the flag so the nudge is not counted.
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/home"
cp "$settings" "$scratch/settings.json"
touch "$scratch/.ponytail-statusline-nudged"

# run_hooks <root> <event> <stdin json>: the context the event's hooks add
run_hooks() {
  local root="$1" event="$2" input="$3" files=() f hook cmd out ctx
  mapfile -t files < <(jq -r '.hooks // empty | if type == "string" then [.] else . end | .[]' \
    "$root/.claude-plugin/plugin.json" 2>/dev/null)
  ((${#files[@]})) || files=(hooks/hooks.json)
  for f in "${files[@]}"; do
    [[ -r $root/$f ]] || continue
    while IFS= read -r hook; do
      cmd=$(jq -r .command <<<"$hook")
      mapfile -t args < <(jq -r '.args // [] | .[]' <<<"$hook")
      args=("${args[@]//\$\{CLAUDE_PLUGIN_ROOT\}/$root}")
      if ((${#args[@]})); then
        out=$(timeout 20 "$cmd" "${args[@]}" <<<"$input") || echo "agents-context: $root: a $event hook failed" >&2
      else
        out=$(timeout 20 bash -c "$cmd" <<<"$input") || echo "agents-context: $root: a $event hook failed" >&2
      fi
      ctx=$(jq -er '.hookSpecificOutput.additionalContext // .additionalContext // .additional_context // empty' <<<"$out" 2>/dev/null) || ctx="$out"
      printf '%s' "$ctx"
    done < <(jq -c --arg e "$event" '.hooks[$e] // [] | .[]
      | select(($e != "SessionStart") or ((.matcher // "") | . == "" or test("startup")))
      | .hooks[] | select(.type == "command")' "$root/$f")
  done
}

# --- plugins (enabled in settings.json, installed in plugins/) ---
mapfile -t plugins < <(jq -r '.enabledPlugins // {} | to_entries[] | select(.value) | .key' "$settings")
installed="$claude/plugins/installed_plugins.json"
if ((${#plugins[@]})) && [[ ! -r $installed ]]; then
  echo "agents-context: cannot read $installed; no plugin rows" >&2
  plugins=()
fi
(
  # the hooks see the env Claude Code gives them (settings.json `env`)
  while IFS=$'\t' read -r k v; do export "$k=$v"; done < <(jq -r '.env // {} | to_entries[] | [.key, (.value | tostring)] | @tsv' "$settings")
  export CLAUDE_CONFIG_DIR="$scratch" CLAUDE_PROJECT_DIR="$PWD" HOME="$scratch/home"
  declare -A roots
  for p in "${plugins[@]}"; do
    root=$(jq -r --arg p "$p" '.plugins[$p][0].installPath // empty' "$installed")
    [[ -n $root && -d $root ]] || {
      echo "agents-context: $p is enabled but not installed" >&2
      continue
    }
    roots[$p]="$root"
    export CLAUDE_PLUGIN_ROOT="$root"
    name=$(jq -r '.name // empty' "$root/.claude-plugin/plugin.json" 2>/dev/null) || true
    name="${name:-${p%@*}}"
    n=0 b=0
    for f in "$root"/skills/*/SKILL.md; do
      [[ -r $f ]] || continue
      n=$((n + 1)) b=$((b + $(listed "$name:" "$f" | bytes)))
    done
    row plugin "$p" "skills ($n)" "$b"
    n=0 b=0
    for f in "$root"/agents/*.md; do
      [[ -r $f ]] || continue
      n=$((n + 1)) b=$((b + $(listed "$name:" "$f" | bytes)))
    done
    row plugin "$p" "agents ($n)" "$b"
    row plugin "$p" SessionStart "$(run_hooks "$root" SessionStart '{"hook_event_name":"SessionStart","source":"startup"}' | bytes)"
  done
  # after every SessionStart: ponytail's SubagentStart reads the mode its SessionStart set.
  # implementer and reviewer: the factory's spawns
  for p in "${!roots[@]}"; do
    export CLAUDE_PLUGIN_ROOT="${roots[$p]}"
    for a in implementer reviewer; do
      row plugin "$p" "SubagentStart:$a" "$(run_hooks "${roots[$p]}" SubagentStart "{\"hook_event_name\":\"SubagentStart\",\"agent_type\":\"$a\"}" | bytes)"
    done
  done
)

# --- user skills (skillOverrides: off and user-invocable-only are not listed) ---
n=0 b=0
for f in "$claude"/skills/*/SKILL.md; do
  [[ -r $f ]] || continue
  s=$(basename "$(dirname "$f")")
  case $(jq -r --arg s "$s" '.skillOverrides[$s] // "on"' "$settings") in
    off | user-invocable-only) continue ;;
    name-only) n=$((n + 1)) b=$((b + ${#s} + 3)) ;;
    *) n=$((n + 1)) b=$((b + $(listed "" "$f" | bytes))) ;;
  esac
done
row user "skills ($n)" "$b"

# --- what a transcript shows: the session and each subagent type's newest spawn ---
# text of a content value: a string, an array of strings or text blocks
txt='def txt: if type == "string" then . elif type == "array" then map(if type == "string" then . else (.text // .content // tostring) end) | join("") else tostring end;'
last() { jq -c --arg t "$2" "select(.type == \$t or .attachment.type == \$t)" "$1" | tail -n 1; }
# The first request's system prompt and tools: the fixed cost, before ToolSearch
# loads deferred tools (later requests carry those too). A tool's size is its
# JSON as sent (name, description, input_schema).
shape() { # <scope> <transcript>; fails without a request shape
  local r n b t
  r=$(jq -c 'select(.type == "api-request-shape") | .shape' "$2" | head -n 1)
  [[ -n $r ]] || return 1
  row "$1" system "$(jq -r '[.system[].text] | join("") | utf8bytelength' <<<"$r")"
  read -r n b < <(jq -r '[.tools[] | tojson | utf8bytelength] | "\(length) \(add // 0)"' <<<"$r")
  row "$1" "tools ($n)" "$b"
  while IFS=$'\t' read -r t b; do row "$1" "tool:$t" "$b"; done < <(jq -r '.tools[] | [.name, (tojson | utf8bytelength)] | @tsv' <<<"$r")
}
listings() { # <scope> <transcript>: listings, instructions, hook context
  local r
  r=$(last "$2" skill_listing)
  [[ -z $r ]] || row "$1" skill_listing "$(jq -r '.attachment.content | tostring | utf8bytelength' <<<"$r")"
  for t in agent_listing_delta deferred_tools_delta; do
    r=$(last "$2" $t)
    [[ -z $r ]] || row "$1" "${t%_delta}" "$(jq -r '.attachment.addedLines // [] | join("\n") | utf8bytelength' <<<"$r")"
  done
  # the advisor tool's instructions (a model setting, not a tool schema)
  r=$(last "$2" advisor_tool)
  [[ -z $r ]] || row "$1" advisor "$(jq -r "$txt"' .rendered | txt | utf8bytelength' <<<"$r")"
}

if [[ -z $session ]]; then
  session=$(find "$claude/projects/$(printf '%s' "$PWD" | sed 's/[^A-Za-z0-9]/-/g')" -maxdepth 1 -name '*.jsonl' \
    -printf '%T@ %p\n' 2>/dev/null | sort -rn | head -n 1 | cut -d' ' -f2-) || true
fi
if [[ ! -r $session ]]; then
  echo "agents-context: no session transcript (${session:-none for $PWD}); no session or spawn rows" >&2
else
  shape session "$session" || true
  listings session "$session"
  r=$(last "$session" instructions)
  [[ -z $r ]] || while IFS=$'\t' read -r path b; do row session "instructions:$path" "$b"; done < <(jq -r '.attachment.files[] | [.path, (.content | utf8bytelength)] | @tsv' <<<"$r")

  declare -A seen
  while read -r _ meta; do
    t=$(jq -r '.agentType // "?"' "$meta")
    [[ -z ${seen[$t]:-} ]] || continue
    seen[$t]=1
    f="${meta%.meta.json}.jsonl"
    [[ -r $f ]] || continue
    scope="spawn:$t"
    echo "agents-context: $scope is $f" >&2
    # without request shapes (older transcripts): the prompt snapshot, whose
    # tools[].schema is the tool as sent
    if shape "$scope" "$f" >"$scratch/shape"; then
      grep -v $'\ttool:' "$scratch/shape" || true
    else
      r=$(last "$f" prompt_snapshot)
      [[ -z $r ]] || row "$scope" system "$(jq -r "$txt"' .attachment.systemPrompt | txt | utf8bytelength' <<<"$r")"
      r=$(jq -c 'select(.attachment.type == "prompt_snapshot" and .attachment.tools) | .attachment.tools' "$f" | tail -n 1)
      [[ -z $r ]] || row "$scope" "tools ($(jq length <<<"$r"))" "$(jq -r '[.[] | .schema // . | tojson | utf8bytelength] | add // 0' <<<"$r")"
    fi
    listings "$scope" "$f"
    r=$(last "$f" instructions)
    [[ -z $r ]] || row "$scope" instructions "$(jq -r '[.attachment.files[].content | utf8bytelength] | add // 0' <<<"$r")"
    # the spawn's own SubagentStart context and preloaded skills, each text once
    # (compaction re-runs SessionStart hooks; a resumed agent records its start again)
    row "$scope" hook_context "$(jq -rs "$txt"' [.[] | select(.attachment.type == "hook_additional_context"
      and (.attachment.hookEvent // "SubagentStart") == "SubagentStart") | .attachment.content | txt]
      | unique | join("") | utf8bytelength' "$f")"
    row "$scope" preloaded_skills "$(jq -rs "$txt"' [.[] | select(.type == "user" and .isMeta) | .message.content | txt
      | select(contains("<command-name>"))] | unique | join("") | utf8bytelength' "$f")"
  done < <(find "${session%.jsonl}/subagents" -name '*.meta.json' -printf '%T@ %p\n' 2>/dev/null | sort -rn)
fi

# --- the repository's own texts (from its root): what the next switch deploys ---
cc=home/flodet/_shared/components/claude-code
if [[ -d $cc && -f flake.nix ]]; then
  for f in "$cc"/{personal,machine,jail}.md "$cc"/agents/*.md "$cc"/skills/*/SKILL.md; do
    row repo "${f#"$cc"/}" "$(bytes <"$f")"
  done
  # nix eval may fetch the flake's inputs and writes nix's eval cache
  hm='.#nixosConfigurations.desktop.config.home-manager.users.flodet'
  if nix eval --raw "$hm.home.file.\".codex/AGENTS.md\".text" >"$scratch/codex"; then
    row codex AGENTS.md "$(bytes <"$scratch/codex")"
  else
    printf 'codex\tAGENTS.md\tnix eval failed\n'
  fi
  # shellcheck disable=SC2016 # a Nix expression, not shell
  if nix eval --json "$hm.xdg.configFile" --apply 'f: builtins.listToAttrs (map (name: { inherit name; value = f.${name}.text; })
      (builtins.filter (n: builtins.match "opencode/.*[.]md" n != null) (builtins.attrNames f)))' >"$scratch/opencode"; then
    while IFS=$'\t' read -r path b; do row opencode "$path" "$b"; done < <(jq -r 'to_entries[] | [.key, (.value | utf8bytelength)] | @tsv' "$scratch/opencode")
  else
    printf 'opencode\t*\tnix eval failed\n'
  fi
fi
