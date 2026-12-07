# checks.pi: pi as installed on the desktop, with its home-manager config,
# offline against the fake OpenAI-compatible server of checks.opencode
# (../opencode/fake-openai.py) on the Qwen server's default address.
# Usage: test.sh <pi> <models.json> <settings.json> <fake-openai.py> <url> <model id> <git author name>
# Asserts: the config read in place (read-only links), the default model and
# thinking, the request body (model, max_tokens, chat template switches,
# sampling, no top-level reasoning_effort), every thinking level mapped to
# one the Qwen4 template takes, a tool call run with the reasoning sent back
# and the agent's git identity, no request to any other host.
# Needs HOME in a scratch directory, python3, jq, git. Exit 0: all passed;
# 1: the first failed assertion, named.
set -euo pipefail
pi=$1 models=$2 settings=$3 fake=$4 url=$5 model=$6 author=$7
fail() {
  echo "FAIL: $*" >&2
  exit 1
}

echo "==> the config in place"
mkdir -p "$HOME/.pi/agent" "$HOME/work"
ln -s "$models" "$HOME/.pi/agent/models.json"
ln -s "$settings" "$HOME/.pi/agent/settings.json"
cd "$HOME/work"
git init -q .

echo "==> fake server on $url"
listen=${url#http://} listen=${listen%/v1}
echo '[]' >"$HOME/calls.json"
python3 -I "$fake" "$HOME/port" "$HOME/requests.jsonl" "$HOME/calls.json" "$listen" 2>"$HOME/fake.log" &
trap 'kill %1 2>/dev/null || true' EXIT
for _ in $(seq 50); do
  if [ -s "$HOME/port" ]; then break; fi
  sleep 0.1
done
[ -s "$HOME/port" ] || fail "the fake server did not start: $(cat "$HOME/fake.log")"
# any other host goes to the fake as a proxy, which records and refuses it
export HTTP_PROXY=http://$listen HTTPS_PROXY=http://$listen
export http_proxy=$HTTP_PROXY https_proxy=$HTTPS_PROXY NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost

# run <name> <pi arguments...>: one print-mode turn, its requests in <name>.jsonl
run() {
  local name=$1
  shift
  : >"$HOME/requests.jsonl"
  timeout 120 "$pi" -p --no-session "$@" </dev/null >"$HOME/$name.out" 2>"$HOME/$name.err" ||
    fail "pi $*: $(cat "$HOME/$name.err")"
  cp "$HOME/requests.jsonl" "$HOME/$name.jsonl"
  [ -z "$(jq -c 'select(.method != "POST" or .path != "/v1/chat/completions")' "$HOME/$name.jsonl")" ] ||
    fail "pi $*: a request elsewhere: $(jq -c 'select(.path != "/v1/chat/completions") | [.method, .path]' "$HOME/$name.jsonl")"
}
# kwargs <name>: the chat template switches of its first request, keys sorted
kwargs() { jq -cS 'select(.body.messages) | .body.chat_template_kwargs' "$HOME/$1.jsonl" | head -1; }

echo "==> the default model and thinking"
run default "say pong"
grep -q "pong from the fake server" "$HOME/default.out" || fail "no reply from the fake server"
jq -e --arg m "$model" --argjson out "$(jq '.providers.qwen.models[0].maxTokens' "$models")" \
  '.body | .model == $m and .max_tokens == $out and (has("max_completion_tokens") | not) and
  (has("reasoning_effort") | not) and .temperature == 1 and .top_p == 0.95 and .top_k == 20 and
  .min_p == 0 and .stream == true and (.tools | length > 0)' "$HOME/default.jsonl" >/dev/null ||
  fail "the request body: $(jq -c '.body | del(.messages, .tools)' "$HOME/default.jsonl")"
[ "$(kwargs default)" = '{"enable_thinking":true,"preserve_thinking":false,"reasoning_effort":"low"}' ] ||
  fail "default thinking: $(kwargs default)"

echo "==> every thinking level: an effort the template takes"
for level in off:false:off minimal:true:low low:true:low medium:true:high high:true:high xhigh:true:xhigh max:true:xhigh; do
  IFS=: read -r name on effort <<<"$level"
  run "thinking-$name" --thinking "$name" "say pong"
  [ "$(kwargs "thinking-$name")" = "{\"enable_thinking\":$on,\"preserve_thinking\":false,\"reasoning_effort\":\"$effort\"}" ] ||
    fail "--thinking $name: $(kwargs "thinking-$name")"
done

echo "==> a tool call, its reasoning sent back, the agent's git identity"
# shellcheck disable=SC2016 # expanded by pi's bash tool
echo '[{"name": "bash", "arguments": {"command": "printf %s \"$GIT_AUTHOR_NAME\" > who.txt"}}]' >"$HOME/calls.json"
run tool "write who.txt"
echo '[]' >"$HOME/calls.json"
[ -s who.txt ] || fail "the bash tool did not run, or GIT_AUTHOR_NAME is empty"
[ "$(cat who.txt)" = "$author" ] || fail "git identity: $(cat who.txt), not $author"
jq -e 'select(.body.messages) | .body.messages[] | select(.role == "assistant" and .tool_calls) |
  .reasoning_content | startswith("FAKE-REASONING")' "$HOME/tool.jsonl" >/dev/null ||
  fail "the reasoning did not come back on the assistant's turn"

echo "==> the config unchanged"
[ "$(readlink "$HOME/.pi/agent/models.json")" = "$models" ] || fail "models.json replaced"
[ "$(readlink "$HOME/.pi/agent/settings.json")" = "$settings" ] || fail "settings.json replaced"
echo "pi: ok"
