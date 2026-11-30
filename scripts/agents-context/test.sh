# shellcheck shell=bash
# Tests for agents-context, run while building it (scripts/default.nix): a fake
# Claude Code config dir with one enabled and one disabled plugin, a user skill,
# a session transcript and one subagent transcript. No nix, no network.
# usage: test.sh <path to agents-context>
set -euo pipefail
tool="$1"
work=$(mktemp -d)
c="$work/claude"
fail() {
  echo "FAIL: $*" >&2
  echo "--- output:" >&2
  cat "$work/out" >&2
  exit 1
}

# enabled plugin: one skill, one agent, a SessionStart hook (JSON output) and a
# SubagentStart hook (plain text, only for the agent types its env matcher names)
p="$work/plugins/fake"
mkdir -p "$p/.claude-plugin" "$p/hooks" "$p/skills/one" "$p/agents" "$work/plugins/off/skills/two"
echo '{"name":"fake"}' >"$p/.claude-plugin/plugin.json"
cat >"$p/hooks/hooks.json" <<'EOF'
{"hooks":{
 "SessionStart":[{"matcher":"startup|clear","hooks":[{"type":"command","command":"bash \"${CLAUDE_PLUGIN_ROOT}/hooks/start\""}]}],
 "SubagentStart":[{"hooks":[{"type":"command","command":"bash","args":["${CLAUDE_PLUGIN_ROOT}/hooks/sub"]}]}]
}}
EOF
cat >"$p/hooks/start" <<'EOF'
touch "$CLAUDE_CONFIG_DIR/written-by-hook" "$HOME/written-by-hook"
printf '{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"0123456789"}}'
EOF
cat >"$p/hooks/sub" <<'EOF'
grep -qE "\"agent_type\":\"$FAKE_MATCHER\"" && printf abcd
exit 0
EOF
printf -- '---\nname: one\ndescription: d12345\n---\nbody\n' >"$p/skills/one/SKILL.md"
printf -- '---\nname: a\ndescription: x\n---\nbody\n' >"$p/agents/a.md"
printf -- '---\nname: two\ndescription: never listed\n---\n' >"$work/plugins/off/skills/two/SKILL.md"

mkdir -p "$c/plugins" "$c/skills/mine" "$c/skills/hidden" "$c/projects/-w/s1/subagents"
cat >"$c/settings.json" <<'EOF'
{"enabledPlugins":{"fake@m":true,"off@m":false},
 "env":{"FAKE_MATCHER":"implementer"},
 "skillOverrides":{"hidden":"user-invocable-only"}}
EOF
cat >"$c/plugins/installed_plugins.json" <<EOF
{"plugins":{"fake@m":[{"installPath":"$p"}],"off@m":[{"installPath":"$work/plugins/off"}]}}
EOF
printf -- '---\nname: mine\ndescription: m\n---\n' >"$c/skills/mine/SKILL.md"
printf -- '---\nname: hidden\ndescription: h\n---\n' >"$c/skills/hidden/SKILL.md"

# session transcript: the first request shape counts (later ones carry tools
# loaded on demand), of every other kind the last record
s="$c/projects/-w/s1.jsonl"
cat >"$s" <<'EOF'
{"type":"api-request-shape","shape":{"system":[{"type":"text","text":"12345"},{"type":"text","text":"678"}],"tools":[{"name":"Big","d":"xxxxxxxxxx"},{"name":"T"}]}}
{"type":"api-request-shape","shape":{"system":[{"type":"text","text":"12345678"}],"tools":[{"name":"Big","d":"xxxxxxxxxx"},{"name":"T"},{"name":"Loaded"}]}}
{"type":"attachment","attachment":{"type":"skill_listing","content":"- a: b\n"}}
{"type":"attachment","attachment":{"type":"advisor_tool"},"rendered":[{"content":"# Advisor"}]}
{"type":"attachment","attachment":{"type":"instructions","files":[{"path":"/r/CLAUDE.md","content":"abcdef"}]}}
EOF
cat >"$c/projects/-w/s1/subagents/agent-1.meta.json" <<'EOF'
{"agentType":"implementer"}
EOF
cat >"$c/projects/-w/s1/subagents/agent-1.jsonl" <<'EOF'
{"type":"attachment","attachment":{"type":"prompt_snapshot","systemPrompt":["agent body"],"tools":[{"name":"T","description":"dup","schema":{"name":"T"}}]}}
{"type":"attachment","attachment":{"type":"skill_listing","content":"- a: b\n"}}
{"type":"attachment","attachment":{"type":"hook_additional_context","hookEvent":"SubagentStart","content":["ab\ncd"]}}
{"type":"attachment","attachment":{"type":"hook_additional_context","hookEvent":"SessionStart","content":["after compaction"]}}
{"type":"attachment","attachment":{"type":"hook_additional_context","hookEvent":"SubagentStart","content":["ab\ncd"]}}
{"type":"attachment","attachment":{"type":"agent_listing_delta","addedLines":["- a: b","- c: d"]}}
{"type":"user","isMeta":true,"message":{"content":[{"type":"text","text":"<command-name>s:tdd</command-name>1234\n567"}]}}
{"type":"user","isMeta":true,"message":{"content":[{"type":"text","text":"<command-name>s:tdd</command-name>1234\n567"}]}}
{"type":"user","message":{"content":"the brief"}}
EOF

# a newer spawn with request shapes: they win over its snapshot
cat >"$c/projects/-w/s1/subagents/agent-2.meta.json" <<'EOF'
{"agentType":"reviewer"}
EOF
cat >"$c/projects/-w/s1/subagents/agent-2.jsonl" <<'EOF'
{"type":"attachment","attachment":{"type":"prompt_snapshot","systemPrompt":["ignored"],"tools":[{"name":"T","schema":{"name":"T"}},{"name":"U","schema":{"name":"U"}}]}}
{"type":"api-request-shape","shape":{"system":[{"type":"text","text":"rev"}],"tools":[{"name":"T"}]}}
EOF
touch -d '1 minute ago' "$c/projects/-w/s1/subagents/agent-1.meta.json"

mkdir "$work/home"
export HOME="$work/home"
rc=0
(cd "$work" && "$tool" --claude-dir "$c" --session "$s") >"$work/out" 2>&1 || rc=$?
((rc == 0)) || fail "exit $rc"
row() { grep -qFx -- "$(printf '%s\t' "$@" | sed 's/\t$//')" "$work/out" || fail "no row: $*"; }

# plugins: listing = "- fake:one: d12345\n", agents = "- fake:a: x\n"
row plugin fake@m "skills (1)" 19 5
row plugin fake@m "agents (1)" 12 3
row plugin fake@m SessionStart 10 3
row plugin fake@m SubagentStart:implementer 4 1
row plugin fake@m SubagentStart:reviewer 0 0
grep -q 'off@m' "$work/out" && fail "a disabled plugin was measured"
# user skills: "- mine: m\n"; user-invocable-only is not listed
row user "skills (1)" 10 3
# the hooks ran in a scratch config dir, never in the real one
[[ ! -e "$c/written-by-hook" ]] || fail "a hook wrote into the claude dir"
[[ ! -e "$HOME/written-by-hook" ]] || fail "a hook wrote into HOME"
# session: the last request shape
row session system 8 2
row session "tools (2)" 43 11
row session tool:Big 31 8
row session skill_listing 7 2
row session instructions:/r/CLAUDE.md 6 2
row session advisor 9 3
# one subagent spawn
row spawn:implementer system 10 3
row spawn:implementer "tools (1)" 12 3
row spawn:implementer skill_listing 7 2
# its SubagentStart text once, newline included; not the compaction's SessionStart
row spawn:implementer hook_context 5 2
row spawn:implementer agent_listing 13 4
row spawn:implementer preloaded_skills 42 11
row spawn:reviewer system 3 1
row spawn:reviewer "tools (1)" 12 3
! grep -q $'^spawn:reviewer\ttool:' "$work/out" || fail "per-tool rows for a spawn"

# a missing transcript is reported, not fatal; plugin rows still come
rc=0
(cd "$work" && "$tool" --claude-dir "$c" --session "$work/none.jsonl") >"$work/out" 2>&1 || rc=$?
((rc == 0)) || fail "exit $rc without a transcript"
grep -q 'no session transcript' "$work/out" || fail "missing transcript not reported"
row plugin fake@m SessionStart 10 3

# no --session and no transcripts for $PWD, an enabled plugin but no
# installed_plugins.json: both reported, the run goes on
c2="$work/bare"
mkdir -p "$c2/skills/mine"
echo '{"enabledPlugins":{"fake@m":true}}' >"$c2/settings.json"
cp "$c/skills/mine/SKILL.md" "$c2/skills/mine/"
rc=0
(cd "$work" && "$tool" --claude-dir "$c2") >"$work/out" 2>&1 || rc=$?
((rc == 0)) || fail "exit $rc on a bare claude dir"
grep -q 'cannot read .*installed_plugins.json' "$work/out" || fail "missing installed_plugins.json not reported"
grep -q 'no session transcript' "$work/out" || fail "missing transcripts not reported"
row user "skills (1)" 10 3

# unknown option: usage, exit 2
rc=0
"$tool" --bogus >"$work/out" 2>&1 || rc=$?
((rc == 2)) || fail "--bogus: exit $rc, want 2"
echo "agents-context: all tests passed"
