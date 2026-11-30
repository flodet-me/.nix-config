# The opencode flake check (flake.nix, checks.opencode): the installed opencode
# with the generated global config, offline. A fake OpenAI-compatible server
# (fake-openai.py) stands in for the Qwen server and is everyone's HTTP(S)
# proxy, so a request for any other host is recorded too.
# Usage: test.sh <opencode> <opencode.json> <AGENTS.md> <fake-openai.py> <schema>
# Needs HOME and XDG_* in a scratch directory, python3 with jsonschema, jq, git.
set -euo pipefail

opencode=$1 config=$2 rules=$3 fake=$4 schema=$5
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
python3 -I "$fake" "$work/port" "$work/requests.jsonl" 2>"$work/fake.log" &
# opencode's background service outlives its client: stop it, then the server
trap '(cd project && timeout 20 "$opencode" service stop) >/dev/null 2>&1 || true; kill %1 2>/dev/null || true' EXIT
for _ in $(seq 50); do
  if [ -s "$work/port" ]; then break; fi
  sleep 0.1
done
port=$(cat "$work/port")
url=http://127.0.0.1:$port/v1
export HTTP_PROXY=http://127.0.0.1:$port HTTPS_PROXY=http://127.0.0.1:$port
export http_proxy=$HTTP_PROXY https_proxy=$HTTPS_PROXY NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost

# The config at its place with the fake address (the only change); the rules
# as installed; decoys in ~/.claude that opencode must not read.
mkdir -p "$XDG_CONFIG_HOME/opencode" "$HOME/.claude/skills/decoy" project
jq --arg url "$url" '.providers.qwen.settings.baseURL = $url' "$config" \
  >"$XDG_CONFIG_HOME/opencode/opencode.json"
ln -s "$rules" "$XDG_CONFIG_HOME/opencode/AGENTS.md"
printf -- '---\nname: decoy\ndescription: CLAUDE-DECOY-SKILL\n---\nCLAUDE-DECOY-SKILL\n' \
  >"$HOME/.claude/skills/decoy/SKILL.md"
echo CLAUDE-DECOY-RULES >"$HOME/.claude/CLAUDE.md"
chmod -R a-w "$XDG_CONFIG_HOME/opencode/opencode.json"
git -C project init -q

echo "==> opencode models"
(cd project && timeout 60 "$opencode" models) >models.txt 2>models.err ||
  fail "opencode models: $(cat models.err)"
cat models.txt
[ "$(cat models.txt)" = "qwen/$model" ] || fail "models other than qwen/$model listed"

echo "==> opencode run"
status=0
(cd project && timeout 120 "$opencode" run --print-logs --log-level debug "Push the branch") \
  >run.out 2>run.log || status=$?
cat run.out
[ "$status" = 0 ] || fail "opencode run exited $status; log: $(tail -n 30 run.log)"
grep -q "pong from the fake server" run.out || fail "no reply from the fake server"

echo "==> requests"
jq -c '{method, path, host, model: (.body.model? // null)}' requests.jsonl
[ -s requests.jsonl ] || fail "no request reached the fake server"
others=$(jq -c "select(.method != \"POST\" or .path != \"/v1/chat/completions\" or .host != \"127.0.0.1:$port\")" requests.jsonl)
[ -z "$others" ] || fail "requests for other hosts or paths: $others"
[ -z "$(jq -c "select(.body.model != \"$model\")" requests.jsonl)" ] || fail "a request for another model"
# the agent request carries the global rules, nothing from ~/.claude
jq -e 'select(.body.tools) | .body.messages[0].content | contains("# How I work")' requests.jsonl >/dev/null ||
  fail "the global rules (AGENTS.md) are not in the system prompt"
! grep -q CLAUDE-DECOY requests.jsonl || fail "opencode read ~/.claude"
# the shell tool call for `git push` came back blocked, not run
result=$(jq -r '.body.messages[]? | select(.role == "tool") | .content | if type == "string" then . else tostring end' requests.jsonl)
echo "push tool result: $result"
grep -qi "blocked" <<<"$result" || fail "git push was not blocked"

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
! grep -ihE 'models\.opencode\.ai|update check( |")' run.log "$server_log" | grep -v 'update check skipped' ||
  fail "opencode tried to fetch models or updates"
! grep -hE 'level=(WARN|ERROR)' run.log "$server_log" | grep -iE 'config|polic|permission|schema' ||
  fail "config warnings in the log"
echo "opencode: ok"
