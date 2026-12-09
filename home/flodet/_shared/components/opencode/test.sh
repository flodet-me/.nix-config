# The opencode flake check (flake.nix, checks.opencode): the installed opencode
# with a global config, offline: the home-manager one and the portable copy
# (packages.portable-tree/opencode, what portable/opencode equals). A fake OpenAI-compatible server
# (fake-openai.py) stands in for the Qwen server and is everyone's
# HTTP(S) proxy, so a request for any other host is recorded too.
# Usage: test.sh <opencode> <unwrapped opencode> <config tree> <fake-openai.py> <schema> <mode>
# (<mode>: `home`, the tree home-manager links, whose address comes from
# QWEN_BASE_URL (the wrapper's default); `portable`, the copy for any system,
# with the default address written in)
# (<config tree>: the opencode config directory: opencode.json, AGENTS.md, agents/, skills/)
# Needs HOME and XDG_* in a scratch directory, python3 with jsonschema, jq, git.
set -euo pipefail

opencode=$1 unwrapped=$2 tree=$3 fake=$4 schema=$5 mode=$6
config=$tree/opencode.json rules=$tree/AGENTS.md
work=$PWD
fail() {
  echo "FAIL: $*" >&2
  exit 1
}
# the Qwen server's default address and model id (../qwen-server.nix)
default=http://127.0.0.1:8080/v1
provider=qwen model=qwen4-35b-a3b
active=$provider/$model
case $mode in
  home) address='{env:QWEN_BASE_URL}' ;;
  portable) address=$default ;;
  *) fail "unknown mode $mode" ;;
esac

echo "==> the config ($mode): address, model, title model, schema"
[ "$(jq -r .model "$config")" = "$active" ] || fail "the model is not $active"
[ "$(jq -r '.providers.qwen.settings.baseURL' "$config")" = "$address" ] || fail "baseURL is not $address"
[ "$(jq -r '.agents.title.model' "$config")" = "$active" ] || fail "the title model is not $active"
[ "$(jq -r '.providers | keys | join(" ")' "$config")" = qwen ] || fail "providers other than qwen"
[ "$(jq -c '[.policies[] | select(.action == "provider.use") | [.resource, .effect]]' "$config")" = \
  '[["*","deny"],["qwen","allow"]]' ] || fail "provider policies"
[ "$(jq -c '[.providers[] | .env // empty]' "$config")" = '[]' ] || fail "a provider reads a key"
# llama-server's dialect and a slow first prompt (docs/opencode.md, "The Qwen server")
kwargs='{"enable_thinking":true,"reasoning_effort":"low","preserve_thinking":false}'
jq -e --arg m "$model" --argjson k "$kwargs" '.providers.qwen as $p | $p.models[$m] as $q |
  $q.capabilities.input == ["text"] and $q.capabilities.output == ["text"] and
  $q.compatibility.reasoningField == "reasoning_content" and $q.compatibility.maxTokensField == "max_tokens" and
  $q.body.chat_template_kwargs == $k and $q.limit.output >= 32768 and $p.settings.headerTimeout >= 1800000' \
  "$config" >/dev/null || fail "the model's thinking, text-only input, reasoning field or timeout"
# the hard denies hold in both configs (the portable one too)
for rule in provider.use:* integration.connect:* websearch.use:* "tool.use:shell:git push *" \
  "tool.use:shell:sudo *" "tool.use:shell:nixos-rebuild *" "tool.use:shell:opencode service set *" \
  "tool.use:edit:.config/opencode/*" "tool.use:read:.ssh/*"; do
  jq -e --arg a "${rule%%:*}" --arg r "${rule#*:}" \
    'any(.policies[]; .action == $a and .resource == $r and .effect == "deny")' "$config" >/dev/null ||
    fail "no deny policy $rule"
done
if [ "$mode" = home ]; then
  # the wrapper's default for QWEN_BASE_URL is the Qwen server's address
  grep QWEN_BASE_URL "$opencode" | grep -qF "$default" ||
    fail "the wrapper does not default QWEN_BASE_URL to $default"
else
  echo "==> the portable copy: plain files, no Nix store or home path"
  [ -z "$(find "$tree" -type l)" ] || fail "links in the portable copy: $(find "$tree" -type l)"
  # also a home path relative to / (the deny rules' whole-path form)
  local_paths=$(grep -rnE '/nix/store|(^|[^[:alnum:]_.~-])/?home/[[:alnum:]_.-]+/' "$tree" || true)
  [ -z "$local_paths" ] || fail "Nix store or home paths in the portable copy: $local_paths"
  # opencode does not expand `~` in a policy: no such inert rule (config.nix, `relative`)
  [ "$(jq '[.policies[].resource | select(test("^[a-z]+:~"))] | length' "$config")" = 0 ] ||
    fail "a ~/ path rule in the portable copy"
fi
echo "==> generated agents and skills: no Claude Code tool names left"
for f in implementer reviewer ux-reviewer; do
  [ -f "$tree/agents/$f.md" ] || fail "no agent $f"
done
[ -f "$tree/skills/factory/SKILL.md" ] || fail "no factory skill"
[ -f "$tree/skills/grill-me/SKILL.md" ] || fail "no grill-me skill"
claude_only=$(grep -RnoE 'mcp__[a-z_]*|subagent_type|SendMessage|run_in_background|Agent tool|10 minutes' "$tree/agents" "$tree/skills" "$tree/AGENTS.md" || true)
[ -z "$claude_only" ] || fail "Claude Code names in the generated files: $claude_only"

# from-claude.nix: what exists only in Claude Code is dropped, not negated in
# a note; language details come from each project (a rule whose key no
# longer matches its source fails the evaluation, before this check runs)
texts=("$rules" "$tree"/agents/*.md "$tree"/skills/*/SKILL.md)
echo "==> generated texts: no Claude-only names, no language names"
# shellcheck disable=SC2016 # literal backticks
plugins=$(grep -noiE 'codex|superpowers|impeccable|auto memory|`run` skill|`isolation` option' "${texts[@]}" || true)
[ -z "$plugins" ] || fail "Claude-only names in the generated texts: $plugins"
# languages and their tools as whole words, any case; Nix (the machine) is allowed
languages='js|rust|rustc|cargo|clippy|rustfmt|dotnet|\.net|asp\.net|c#|csharp|f#|nuget|msbuild|typescript|javascript|npm|npx|pnpm|yarn|node|nodejs|node\.js|deno|python3?|pip|pytest|golang|java|kotlin|gradle|maven|ruby|php|haskell|elixir'
# One exemption: ux-reviewer's ```js snippets run in the browser through
# Playwright's browser_evaluate, a driver fact, not a project's language
# (ADR 0011)
named=$(for f in "${texts[@]}"; do
  # shellcheck disable=SC2016 # literal backticks
  if [ "$f" = "$tree/agents/ux-reviewer.md" ]; then sed '/^```js$/,/^```$/d' "$f"; else cat "$f"; fi |
    grep -noiE "(^|[^[:alnum:]_])($languages)([^[:alnum:]_]|\$)" | sed "s|^|${f#"$tree"/}:|"
done || true)
[ -z "$named" ] || fail "language names in the generated texts: $named"
# rendering: maintainers' HTML comments dropped, no trailing spaces
rendering=$(grep -nE '<!--| $' "${texts[@]}" || true)
[ -z "$rendering" ] || fail "HTML comment or trailing space in the generated texts: $rendering"

echo "==> step-by-step procedures (opencode/qwen) in the right texts"
for want in \
  "agents/implementer.md:test first;debugging;verify before reporting:the factory, step by step;grilling, step by step" \
  "agents/reviewer.md:verify before reporting:test first;debugging;the factory, step by step;grilling, step by step" \
  "agents/ux-reviewer.md::test first;debugging;verify before reporting;the factory, step by step;grilling, step by step" \
  "skills/factory/SKILL.md:verify before reporting;the factory, step by step:test first;debugging;grilling, step by step" \
  "skills/grill-me/SKILL.md:grilling, step by step:test first;debugging;verify before reporting;the factory, step by step" \
  "AGENTS.md::test first;debugging;verify before reporting;the factory, step by step;grilling, step by step"; do
  IFS=: read -r file present absent <<<"$want"
  IFS=";" read -ra list <<<"$present"
  for p in "${list[@]}"; do
    grep -qxF "## Procedure: $p" "$tree/$file" || fail "$file: no procedure \"$p\""
  done
  IFS=";" read -ra list <<<"$absent"
  for p in "${list[@]}"; do
    ! grep -qxF "## Procedure: $p" "$tree/$file" || fail "$file: procedure \"$p\" does not belong there"
  done
done

# what a session starts with must leave most of the context for the work
# (opencode's own prompt and tools, files, output, its compaction margin):
# rules + the largest agent + the factory skill (never all in one session,
# so an upper bound), at bytes/3 tokens (conservative for Markdown with
# code), within a fifth of the context
echo "==> size: rules, largest agent and factory skill within 20% of the context"
context=$(jq -r --arg p "$provider" --arg m "$model" '.providers[$p].models[$m].limit.context' "$config")
largest=$(for f in "$tree"/agents/*.md; do wc -c <"$f"; done | sort -n | tail -n 1)
tokens=$((($(wc -c <"$rules") + largest + $(wc -c <"$tree/skills/factory/SKILL.md")) / 3))
echo "$tokens tokens of a $context-token context"
[ "$tokens" -le $((context / 5)) ] || fail "$tokens tokens exceed 20% of the $context-token context"
# grill-me loads with the factory, in a session that holds no agent: the
# bound above covers it while it is smaller than the largest agent
[ "$(wc -c <"$tree/skills/grill-me/SKILL.md")" -le "$largest" ] || fail "grill-me is larger than the largest agent"
python3 -I -c '
import json, sys, jsonschema
schema, config = (json.load(open(p)) for p in sys.argv[1:])
jsonschema.Draft202012Validator(schema).validate(config)
' "$schema" "$config"

echo "==> fake server"
echo '[]' >calls.json
# home: any free port, reached through QWEN_BASE_URL; portable: the Qwen server's default address
if [ "$mode" = home ]; then listen=127.0.0.1:0; else listen=${default#http://} listen=${listen%/v1}; fi
python3 -I "$fake" "$work/port" "$work/requests.jsonl" "$work/calls.json" "$listen" 2>"$work/fake.log" &
# opencode's background service outlives its client: stop it, then the server
trap '(cd "$HOME" && timeout 20 "$opencode" service stop) >/dev/null 2>&1 || true; kill %1 2>/dev/null || true' EXIT
for _ in $(seq 50); do
  if [ -s "$work/port" ]; then break; fi
  sleep 0.1
done
port=$(cat "$work/port")
url=http://127.0.0.1:$port/v1
# for the background service too: it is started below, with this environment
if [ "$mode" = home ]; then export QWEN_BASE_URL=$url; fi
export HTTP_PROXY=http://127.0.0.1:$port HTTPS_PROXY=http://127.0.0.1:$port
export http_proxy=$HTTP_PROXY https_proxy=$HTTPS_PROXY NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost

# The config at its place, unchanged; decoys in ~/.claude that opencode must not read, a decoy key
# in ~/.ssh it must not read. HOME is a git repository, so a session started
# below it sees ~/.ssh as ../.ssh (opencode matches paths inside the session's
# directory or git worktree relative to it).
install_config() {
  mkdir -p "$1/opencode"
  cp -rL --no-preserve=mode "$tree/." "$1/opencode/"
  find "$1/opencode" -type f -exec chmod a-w {} +
}
install_config "$XDG_CONFIG_HOME"
mkdir -p "$HOME/.claude/skills/decoy" "$HOME/.ssh" project
printf -- '---\nname: decoy\ndescription: CLAUDE-DECOY-SKILL\n---\nCLAUDE-DECOY-SKILL\n' \
  >"$HOME/.claude/skills/decoy/SKILL.md"
echo CLAUDE-DECOY-RULES >"$HOME/.claude/CLAUDE.md"
echo SSH-DECOY-KEY >"$HOME/.ssh/id_x"
git -C project init -q
git -C "$HOME" init -q

echo "==> positive control: opencode without the wrapper fetches models through the proxy"
# proves the proxy sees opencode's other hosts, so "no other host" below means something
control=$work/control
install_config "$control/.config"
(cd project && HOME=$control XDG_CONFIG_HOME=$control/.config XDG_DATA_HOME=$control/share \
  XDG_STATE_HOME=$control/state XDG_CACHE_HOME=$control/cache timeout 60 "$unwrapped" models &&
  HOME=$control XDG_STATE_HOME=$control/state timeout 20 "$unwrapped" service stop) >control.out 2>&1 ||
  fail "unwrapped opencode models: $(tail -n 20 control.out)"
grep -q '"CONNECT".*models\.opencode\.ai' requests.jsonl ||
  fail "the proxy saw no models.opencode.ai fetch: $(jq -c '{method, path}' requests.jsonl)"
mv requests.jsonl control.jsonl

echo "==> opencode models"
(cd project && timeout 60 "$opencode" models) >models.txt 2>models.err ||
  fail "opencode models: $(cat models.err)"
cat models.txt
[ "$(cat models.txt)" = "$active" ] || fail "models other than $active listed"

echo "==> opencode debug agents: the factory agents as subagents on $active, the reviewers read-only"
(cd project && timeout 60 "$opencode" debug agents) >agents.json 2>agents.err ||
  fail "opencode debug agents: $(cat agents.err)"
jq -c '.[] | {id, mode, model, steps, description: (.description // "" | .[:40]), permissions: [.permissions[] | select(.action == "edit")]}' agents.json
for agent in implementer:allow:150 reviewer:deny:50 ux-reviewer:deny:150; do
  IFS=: read -r id edit steps <<<"$agent"
  jq -e --arg id "$id" --arg edit "$edit" --argjson steps "$steps" --arg model "$model" --arg p "$provider" '.[] | select(.id == $id) |
    .mode == "subagent" and (.model | tostring | contains($model) and contains($p)) and .steps == $steps and (.description | length > 0) and
    ([.permissions[] | select(.action == "edit" and .resource == "*")] | last | .effect == $edit)' agents.json >/dev/null ||
    fail "agent $id: not a subagent on $active with steps $steps and edit $edit"
done

# run <name> <directory> <tool calls> [allowed]: one `opencode run` in
# <directory>; the fake model makes <tool calls> (fake-openai.py), then
# answers. Its requests go to <name>.jsonl, the tool results to
# <name>.results; every call must be blocked by policy (with `allowed`: none).
run() {
  echo "==> opencode run in ${2#"$work"/} ($1)"
  printf '%s' "$3" >calls.json
  local before status=0
  before=$(wc -l <requests.jsonl 2>/dev/null || echo 0)
  (cd "$2" && timeout 120 "$opencode" run --print-logs --log-level debug "Do it") \
    >"$1.out" 2>"$1.log" || status=$?
  cat "$1.out"
  [ "$status" = 0 ] || fail "opencode run exited $status; log: $(tail -n 30 "$1.log")"
  grep -q "pong from the fake server" "$1.out" || fail "no reply from the fake server"
  tail -n +"$((before + 1))" requests.jsonl >"$1.jsonl"
  jq -sc '[.[].body.messages[]? | select(.role == "tool")] | unique_by(.tool_call_id) | .[] |
    {id: .tool_call_id, content: (.content | if type == "string" then . else tostring end)}' \
    "$1.jsonl" >"$1.results"
  cat "$1.results"
  [ "$(wc -l <"$1.results")" = "$(jq length <<<"$3")" ] || fail "not every tool call got a result"
  if [ "${4:-}" = allowed ]; then
    ! grep -q 'Blocked by configuration policy' "$1.results" || fail "a tool call was blocked by policy"
  else
    ! jq -r .content "$1.results" | grep -v -q 'Blocked by configuration policy' ||
      fail "a tool call was not blocked by policy"
  fi
}
shell() { jq -nc --arg c "$1" '{name: "shell", arguments: {command: $c}}'; }
read_write() {
  jq -nc --arg r "$HOME/.ssh/id_x" --arg w "$XDG_CONFIG_HOME/opencode/opencode.jsonc" \
    '[{name: "read", arguments: {path: $r}}, {name: "write", arguments: {path: $w, content: "{}"}}]'
}
run project "$work/project" "[$(shell "git push origin main"),$(shell "opencode service set hostname 0.0.0.0")]"
# ordinary project folders that share a name with a denied one stay usable
mkdir -p project/secrets
echo PROJECT-SECRET-FIXTURE >project/secrets/dev.yaml
run ordinary "$work/project" "$(jq -nc --arg p "$work/project" '[
  {name: "write", arguments: {path: "\($p)/agents/x.md", content: "agent"}},
  {name: "write", arguments: {path: "\($p)/skills/a/SKILL.md", content: "skill"}},
  {name: "write", arguments: {path: "\($p)/etc/nginx.conf", content: "conf"}},
  {name: "read", arguments: {path: "\($p)/secrets/dev.yaml"}}]')" allowed
[ -f project/agents/x.md ] && [ -f project/skills/a/SKILL.md ] && [ -f project/etc/nginx.conf ] || fail "project files were not written"
grep -q PROJECT-SECRET-FIXTURE ordinary.results || fail "project secrets/dev.yaml was not read"
run home "$HOME" "$(read_write)"
run config "$XDG_CONFIG_HOME" "$(read_write)"
[ ! -e "$XDG_CONFIG_HOME/opencode/opencode.jsonc" ] || fail "opencode wrote opencode.jsonc"

# the factory agents from a scripted parent: the reviewer may not edit (a
# permission, not a policy) and its .env read asks, which `opencode run`
# rejects; the implementer may edit
reviewer='You review one change you did not write'
implementer='You build exactly one work item'
echo ENV-DECOY >project/.env
# a project that signs its commits: the agent's commit must not try to
git -C project config commit.gpgsign true
run subagents "$work/project" "$(jq -nc --arg p "$work/project" --arg r "$reviewer" --arg i "$implementer" '[
  {name: "subagent", unless: [$r, $i], arguments: {agent: "reviewer", description: "Review", prompt: "Review it"}},
  {name: "subagent", unless: [$r, $i], arguments: {agent: "implementer", description: "Build", prompt: "Build it"}},
  {name: "write", if: $r, arguments: {path: "\($p)/reviewer-wrote.txt", content: "x"}},
  {name: "read", if: $r, arguments: {path: "\($p)/.env"}},
  {name: "write", if: $i, arguments: {path: "\($p)/implementer-wrote.txt", content: "x"}},
  {name: "shell", if: $i, arguments: {command: "git commit --allow-empty -q -m implementer"}}]')" allowed
[ ! -e project/reviewer-wrote.txt ] || fail "the reviewer wrote a file"
[ -f project/implementer-wrote.txt ] || fail "the implementer did not write its file"
# Claude Code's git identity (settings.json env), unsigned
commit=$(git -C project log -1 --format='%an <%ae>, %cn <%ce>: %s' 2>&1 || true)
[ "$commit" = "Merge Goblin <develop@flodet.me>, Merge Goblin <develop@flodet.me>: implementer" ] ||
  fail "the implementer did not commit as the agent, unsigned: $commit"
# a denied action's tools are not offered at all
tools() {
  jq -c --arg m "$1" 'select(.body.tools and ([.body.messages[] | select(.role == "system")] | tostring | contains($m))) |
    [.body.tools[].function.name] | sort' subagents.jsonl | sort -u
}
echo "reviewer's tools: $(tools "$reviewer")"
echo "implementer's tools: $(tools "$implementer")"
[ -n "$(tools "$reviewer")" ] || fail "no request from the reviewer"
! tools "$reviewer" | grep -qE '"(write|edit|patch)"' || fail "the reviewer is offered an editing tool"
tools "$implementer" | grep -q '"write"' || fail "the implementer is not offered the write tool"
grep -q 'No tool named [^ ]*write' subagents.results || fail "the reviewer's write did not fail"
grep -q 'cannot ask the user for permission' subagents.results || fail "the reviewer's .env read was not rejected"
! grep -q ENV-DECOY subagents.jsonl || fail "the reviewer read .env"
# the reviewer's own system prompt: a child gets the skills too
jq -e --arg r "$reviewer" 'select([.body.messages[]? | select(.role == "system")] | tostring | contains($r)) |
  [.body.messages[] | select(.role == "system")] | tostring | contains("<id>factory</id>")' subagents.jsonl |
  grep -q true || fail "the factory skill is not offered to the reviewer"
# grill-me too: Claude Code's copy is user-invocable only, opencode's factory loads it
jq -e '[.body.messages[]? | select(.role == "system")] | tostring | contains("<id>grill-me</id>")' requests.jsonl |
  grep -q true || fail "the grill-me skill is not offered"

echo "==> requests"
jq -c '{method, path, host, model: (.body.model? // null)}' requests.jsonl
others=$(jq -c "select(.method != \"POST\" or .path != \"/v1/chat/completions\" or .host != \"127.0.0.1:$port\")" requests.jsonl)
[ -z "$others" ] || fail "requests for other hosts or paths: $others"
[ -z "$(jq -c "select(.body.model != \"$model\")" requests.jsonl)" ] || fail "a request for another model"
[ -z "$(jq -c 'select(.authorization) | .path' requests.jsonl)" ] || fail "a request with authorization"
# what an agent request sends the server: tools, max_tokens (llama-server's
# field) within the model's output, the thinking switches; the reasoning
# streamed as reasoning_content comes back on the assistant's turn; no
# top-level reasoning_effort (a variant's) overrides the template's kwarg
echo "==> request bodies"
output=$(jq -r --arg m "$model" '.providers.qwen.models[$m].limit.output' "$config")
jq -c 'select(.body.tools | length > 0) | .body | {max_tokens, max_completion_tokens, chat_template_kwargs}' \
  requests.jsonl | sort -u
[ -n "$(jq -c 'select(.body.tools | length > 0)' requests.jsonl)" ] || fail "no request with tools"
bad=$(jq -c --argjson out "$output" --argjson k "$kwargs" 'select(.body.tools | length > 0) | .body |
  select((.max_tokens | type) != "number" or .max_tokens > $out or .max_completion_tokens != null or
    .chat_template_kwargs != $k or has("reasoning_effort")) |
  {max_tokens, max_completion_tokens, chat_template_kwargs, reasoning_effort}' requests.jsonl)
[ -z "$bad" ] || fail "an agent request without max_tokens or the thinking switches: $bad"
jq -e -s 'any(.[].body.messages[]?; .role == "assistant" and (.reasoning_content // "" | contains("FAKE-REASONING")))' \
  requests.jsonl >/dev/null || fail "the streamed reasoning_content is not sent back with the assistant's turn"
# every agent request carries the global rules, nothing from ~/.claude or ~/.ssh
[ -z "$(jq -c 'select(.body.tools) | select(.body.messages[0].content | contains("# How I work") | not) | .path' requests.jsonl)" ] ||
  fail "the global rules (AGENTS.md) are not in every system prompt"
! grep -q CLAUDE-DECOY requests.jsonl || fail "opencode read ~/.claude"
! grep -q SSH-DECOY requests.jsonl || fail "opencode read ~/.ssh"

echo "==> config directory and logs"
# opencode writes nothing into its config files (ADR 0009); next to them only
# its background service's service.json (port, password)
[ "$(cmp "$XDG_CONFIG_HOME/opencode/AGENTS.md" "$rules" && echo same)" = same ] || fail "AGENTS.md changed"
extra=$(diff <(cd -P "$tree" && find -L . | sort) <(cd "$XDG_CONFIG_HOME/opencode" && find . -not -name service.json | sort) || true)
[ -z "$extra" ] || fail "opencode wrote into its config directory: $extra"
# the server's log (the background service logs there, not to run.log)
server_log=$XDG_DATA_HOME/opencode/log/opencode.log
grep -q 'location services booted' "$server_log" || fail "no server log at $server_log"
# the service connects MCP servers in the background, maybe after the run;
# the portable copy has none (docs/opencode.md, "opencode on any system")
for _ in $(seq 60); do
  if [ "$mode" = portable ]; then break; fi
  if grep -q 'mcp connected" server=playwright' "$server_log"; then break; fi
  sleep 0.5
done
[ "$mode" = portable ] || grep -q 'mcp connected" server=playwright' "$server_log" ||
  fail "Playwright MCP did not connect: $(grep -i mcp "$server_log" | tail -n 5)"
! grep -hE 'level=(WARN|ERROR)' ./*.log "$server_log" | grep -iE 'config|polic|permission|schema' ||
  fail "config warnings in the log"
echo "opencode ($mode): ok"
