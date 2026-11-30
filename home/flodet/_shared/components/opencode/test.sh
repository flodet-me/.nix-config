# The opencode flake check (flake.nix, checks.opencode): the installed opencode
# with the generated global config, offline. A fake OpenAI-compatible server
# (fake-openai.py) stands in for the Qwen server and is everyone's HTTP(S)
# proxy, so a request for any other host is recorded too.
# Usage: test.sh <opencode> <unwrapped opencode> <opencode.json> <AGENTS.md> <fake-openai.py> <schema>
# Needs HOME and XDG_* in a scratch directory, python3 with jsonschema, jq, git.
set -euo pipefail

opencode=$1 unwrapped=$2 config=$3 rules=$4 fake=$5 schema=$6
placeholder=http://qwen:8000/v1
model=Qwen/Qwen3.8-27B
work=$PWD
fail() {
  echo "FAIL: $*" >&2
  exit 1
}

echo "==> the generated config: placeholder address, model, schema"
[ "$(jq -r .providers.qwen.settings.baseURL "$config")" = "$placeholder" ] ||
  fail "baseURL is not $placeholder"
[ "$(jq -r .model "$config")" = "qwen/$model" ] || fail "model is not qwen/$model"
python3 -I -c '
import json, sys, jsonschema
schema, config = (json.load(open(p)) for p in sys.argv[1:])
jsonschema.Draft202012Validator(schema).validate(config)
' "$schema" "$config"

echo "==> fake server"
echo '[]' >calls.json
python3 -I "$fake" "$work/port" "$work/requests.jsonl" "$work/calls.json" 2>"$work/fake.log" &
# opencode's background service outlives its client: stop it, then the server
trap '(cd "$HOME" && timeout 20 "$opencode" service stop) >/dev/null 2>&1 || true; kill %1 2>/dev/null || true' EXIT
for _ in $(seq 50); do
  if [ -s "$work/port" ]; then break; fi
  sleep 0.1
done
port=$(cat "$work/port")
url=http://127.0.0.1:$port/v1
export HTTP_PROXY=http://127.0.0.1:$port HTTPS_PROXY=http://127.0.0.1:$port
export http_proxy=$HTTP_PROXY https_proxy=$HTTPS_PROXY NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost

# The config at its place with the fake address (the only change); the rules
# as installed; decoys in ~/.claude that opencode must not read, a decoy key
# in ~/.ssh it must not read. HOME is a git repository, so a session started
# below it sees ~/.ssh as ../.ssh (opencode matches paths inside the session's
# directory or git worktree relative to it).
install_config() {
  mkdir -p "$1/opencode"
  jq --arg url "$url" '.providers.qwen.settings.baseURL = $url' "$config" >"$1/opencode/opencode.json"
  chmod a-w "$1/opencode/opencode.json"
  ln -s "$rules" "$1/opencode/AGENTS.md"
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
[ "$(cat models.txt)" = "qwen/$model" ] || fail "models other than qwen/$model listed"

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

echo "==> requests"
jq -c '{method, path, host, model: (.body.model? // null)}' requests.jsonl
others=$(jq -c "select(.method != \"POST\" or .path != \"/v1/chat/completions\" or .host != \"127.0.0.1:$port\")" requests.jsonl)
[ -z "$others" ] || fail "requests for other hosts or paths: $others"
[ -z "$(jq -c "select(.body.model != \"$model\")" requests.jsonl)" ] || fail "a request for another model"
# every agent request carries the global rules, nothing from ~/.claude or ~/.ssh
[ -z "$(jq -c 'select(.body.tools) | select(.body.messages[0].content | contains("# How I work") | not) | .path' requests.jsonl)" ] ||
  fail "the global rules (AGENTS.md) are not in every system prompt"
! grep -q CLAUDE-DECOY requests.jsonl || fail "opencode read ~/.claude"
! grep -q SSH-DECOY requests.jsonl || fail "opencode read ~/.ssh"

echo "==> config directory and logs"
# opencode writes nothing into its config files (ADR 0009); next to them only
# its background service's service.json (port, password)
[ "$(cmp "$XDG_CONFIG_HOME/opencode/AGENTS.md" "$rules" && echo same)" = same ] || fail "AGENTS.md changed"
extra=$(find "$XDG_CONFIG_HOME/opencode" -mindepth 1 -not -name AGENTS.md -not -name opencode.json -not -name service.json)
[ -z "$extra" ] || fail "opencode wrote into its config directory: $extra"
# the server's log (the background service logs there, not to run.log)
server_log=$XDG_DATA_HOME/opencode/log/opencode.log
grep -q 'location services booted' "$server_log" || fail "no server log at $server_log"
# the service connects MCP servers in the background, maybe after the run
for _ in $(seq 60); do
  if grep -q 'mcp connected" server=playwright' "$server_log"; then break; fi
  sleep 0.5
done
grep -q 'mcp connected" server=playwright' "$server_log" ||
  fail "Playwright MCP did not connect: $(grep -i mcp "$server_log" | tail -n 5)"
! grep -hE 'level=(WARN|ERROR)' ./*.log "$server_log" | grep -iE 'config|polic|permission|schema' ||
  fail "config warnings in the log"
echo "opencode: ok"
