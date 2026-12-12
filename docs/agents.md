# Coding agents: what loads, what it costs

What enters the model's context in the three coding agents (Claude Code,
Codex, opencode with Qwen), per session and per subagent spawn, and each
plugin's share. Use it before you add or remove a plugin, skill, hook or
agent: measure with `agents-context`, follow the rules below, and record
the cost here.

The numbers come from goal G-21 (done; its text:
`git show 7200ae5:docs/goals.md`): the baseline A1 measured on 2026-11-30,
then the cuts C1 and W1 (sections "After C1" and "After W1"). Sizes are
bytes; tokens are estimated as bytes / 4 (no tokenizer was run).

## Common tasks

**Measure what loads now.** From the repository root, in the dev shell:

```sh
agents-context                                       # newest session transcript of $PWD's project
agents-context --session ~/.claude/projects/<project>/<id>.jsonl
agents-context --claude-dir /some/other/.claude      # another config dir (default: ~/.claude)
nix run .#agents-context -- --session FILE           # without the dev shell
```

It is read-only and prints one tab-separated row per item: scope, item,
bytes, ~tokens. For example (2026-12-12):

```text
plugin	ponytail@ponytail	skills (6)	1750	438
plugin	ponytail@ponytail	SessionStart	3231	808
user	skills (6)	1282	321
```

On stderr it names the transcript each `spawn:` row comes from
(`agents-context: spawn:implementer is <file>`). What each scope means:
"How it was measured".

**Add a plugin.**

1. Check it against "Rules for adding a plugin" below.
2. Run `agents-context > before.tsv`.
3. Add it as docs/claude-code.md, "Adding or removing a plugin" says, and
   switch.
4. Start a new session, run `agents-context > after.tsv` and compare. Put
   the rows that changed and the reason it is worth them into "Per plugin"
   below.

## If something goes wrong

| You see                                                                          | Probable cause                                              | What to do                                                           |
| -------------------------------------------------------------------------------- | ----------------------------------------------------------- | -------------------------------------------------------------------- |
| `agents-context: cannot read <dir>/settings.json` (exit 1)                       | wrong `--claude-dir`, or Claude Code was never set up there | point `--claude-dir` at a directory with a `settings.json`           |
| `usage: agents-context [--claude-dir DIR] [--session FILE]` (exit 2)             | an unknown option                                           | use only these two options, each with a value                        |
| `agents-context: cannot read .../plugins/installed_plugins.json; no plugin rows` | plugins are enabled but none is installed                   | `claude-plugins-sync`, then run it again                             |
| `agents-context: <plugin> is enabled but not installed`                          | the sync service has not installed it yet                   | `claude-plugins-sync`, then run it again                             |
| `agents-context: <plugin dir>: a SessionStart hook failed` (or `SubagentStart`)  | the hook exited with an error or ran longer than 20 s       | its row counts only what it printed; run the hook by hand to see why |
| `agents-context: no session transcript (...); no session or spawn rows`          | no Claude Code session was started in this directory yet    | start one here, or pass `--session FILE`                             |
| a `codex` or `opencode` row that reads `nix eval failed`                         | the desktop's home-manager config does not evaluate         | run `nix flake check --no-build` to see the error                    |
| no `repo`, `codex` or `opencode` rows                                            | not run from the repository root                            | `cd ~/.nix-config` and run it again                                  |

## Rules for adding a plugin

1. **Local only.** Nothing that needs an online service, account or
   subscription at runtime, and nothing that sends data to a third party
   (docs/claude-code.md, "Which tool for which job", its "Local first"
   paragraph).
2. **Pinned.** The marketplace source names a commit (`rev` in
   `marketplaces`, `claude-code/default.nix`, written as the source's
   `ref`), raised on purpose after reading the diff, like `graphifyVersion`.
   The three third-party marketplaces are pinned; the built-in
   `claude-plugins-official` is not ("Pinning" below).
3. **One job.** It does something no installed plugin, bundled skill or own
   skill does; overlapping skills are hidden or the plugin is not added. The
   job goes into the "Use this one" table in docs/claude-code.md.
4. **Measured cost.** Run `agents-context` before and after; its rows (listing,
   agents, hooks, per session and per spawn) go into the table "Per plugin"
   with the reason it is worth them.
5. **Hooks read before enabling.** Read every `hooks.json` entry and the script
   it runs: what it injects (bytes, on which events, into subagents too), what
   it writes, whether it reaches the network, and which switch turns it off.
6. **Language-specific plugins go to projects**, off globally (`optInPlugins`),
   on in the project's `.claude/settings.json`.

## How it was measured

`agents-context` (`scripts/agents-context/`, tested while built) rows by
scope:

- `plugin`: each enabled plugin's skill listing lines and agent lines (from its
  `SKILL.md` and agent frontmatter, as Claude Code lists them) and the context
  its `SessionStart` and `SubagentStart` hooks add, for `implementer` and
  `reviewer`. The hooks really run, in `$PWD`, with the settings' `env` and
  `CLAUDE_CONFIG_DIR` and `HOME` in a scratch directory, so nothing in
  `~/.claude` or `~` changes. These rows list an agent as its frontmatter
  gives it; Claude Code's own listing adds the agent's tools, so the
  transcript's lines are longer (a plugin's three agents: 942 here, 1,032
  there).
- `user`: the skills in `~/.claude/skills` the model sees (`skillOverrides`
  `off` and `user-invocable-only` are not listed; `name-only` counts the
  name only).
- `session` and `spawn:<agent type>`: what the transcript recorded: the first
  request's system prompt and tool schemas (later requests add the deferred
  tools `ToolSearch` loaded), the skill, agent and deferred-tool listings, the
  advisor's instructions, the instruction files (`CLAUDE.md`, rules,
  `MEMORY.md`), the hook context and the preloaded skills of each agent type's
  newest spawn. Built-in parts (Claude Code's own tools and bundled skills)
  only show up here. A tool counts as its JSON as sent: name, description,
  input schema.
- `repo`, `codex`, `opencode`: the repository's own texts and the generated
  Codex and opencode files (`nix eval` of the desktop's home-manager config),
  that is what the next switch deploys. `nix eval` may fetch the flake's
  inputs and writes nix's evaluation cache; when it fails the row says
  `nix eval failed`.

Caveats for comparing runs:

- The transcript shows the deployed state, the `repo` rows the checkout. On
  2026-11-30 they differ: the running `personal.md` is 4,742 bytes against
  5,205 in the repository, `machine.md` and `ux-reviewer.md` are not deployed
  yet, and `~/.codex/AGENTS.md` is 1,847 bytes against 3,306 generated. W1's
  after-measurement compares `plugin`, `user`, `repo`, `codex` and `opencode`
  rows without a switch; its `session`/`spawn` rows come from a scratch
  session on a fake API (After W1), real ones need a switch.
- ponytail's session text includes a map of the project (370 bytes here), so
  it changes with the project the script runs in.
- A spawn's rows come from the session's newest transcript of that agent
  type (stderr names it); the tables below are an implementer's and a
  reviewer's of a factory session on 2026-11-30. A spawn's `hook_context`
  counts only its `SubagentStart` text, and both it and `preloaded_skills`
  count each text once, so compaction (which re-runs the `SessionStart`
  hooks inside the spawn) and resuming do not inflate them.

Not measured: Claude Code's own system prompt beyond the recorded size (not
ours to change), opencode's own system prompt and tool schemas (no server to
record a request), and whether the Qwen server really serves the configured
context.

## The three harnesses side by side

| Loads                      | Claude Code (2.1.329)                                                                   | Codex (0.171.0)                                        | opencode (Qwen4-35B-A3B)                                                   |
| -------------------------- | --------------------------------------------------------------------------------------- | ------------------------------------------------------ | -------------------------------------------------------------------------- |
| Global rules               | `~/.claude/CLAUDE.md` 227 (graphify), `rules/personal.md` 4,742, `rules/jail.md` 502    | `~/.codex/AGENTS.md`: 3,306 generated (1,847 deployed) | `opencode/AGENTS.md` 8,502 (personal + machine + jail + a 1.6 KB note)     |
| Project rules              | project `CLAUDE.md` + its `@AGENTS.md` (here 1,459 + 8,265), `MEMORY.md` 136            | project `AGENTS.md`                                    | project `AGENTS.md` only; the note tells it to read `CLAUDE.md`            |
| Skill listing              | 57 skills, 19,995: plugins 10,706 (their `plugin` rows: 10,718), bundled 8,683, own 606 | none                                                   | 2 skills (factory, grill-me)                                               |
| Agent listing              | 12 types, 6,165: built-in 4,603, a removed plugin 1,032, own 519, 11 newlines           | none                                                   | 3 agents (implementer, reviewer, ux-reviewer)                              |
| Hook context per session   | 7,345: superpowers 3,417, ponytail 3,231, a removed plugin 697                          | none                                                   | none                                                                       |
| Tool schemas               | 17 tools, 80,093 (Artifact alone 36,933); 30+ deferred tools as names only, 1,184       | built in                                               | built in; Playwright MCP through `execute`                                 |
| MCP                        | Playwright: 25 tools, deferred (880 of names); 20,874 of schemas only when loaded       | none                                                   | Playwright (Code Mode)                                                     |
| Per spawn: agent body      | implementer 3,450, reviewer 2,910 (system prompt as sent)                               | —                                                      | implementer 4,348, reviewer 3,163, ux-reviewer 17,446 (each with the note) |
| Per spawn: everything else | see below                                                                               | —                                                      | global rules again (opencode loads `AGENTS.md` for subagents too)          |
| Model limits               | `autoCompactWindow` 250,000                                                             | its own                                                | context 262,144 then, 65,536 now; output 32,768 (`qwen-server.nix`)        |

### Claude Code, per session (the orchestrator)

| Item                                                   | Bytes   | ~Tokens |
| ------------------------------------------------------ | ------- | ------- |
| System prompt                                          | 9,758   | 2,440   |
| Tool schemas (17)                                      | 80,093  | 20,024  |
| Skill listing (57)                                     | 19,995  | 4,999   |
| Agent listing (12)                                     | 6,165   | 1,542   |
| Deferred tool names                                    | 1,184   | 296     |
| Advisor instructions                                   | 2,054   | 514     |
| Instructions (CLAUDE.md, rules, project files, MEMORY) | 15,331  | 3,833   |
| Hook context (superpowers, ponytail, a removed plugin) | 7,345   | 1,836   |
| Total before the first prompt                          | 141,925 | ~35,500 |

Largest tools: Artifact 36,933, Workflow 5,674, SendFeedback 5,537,
AskUserQuestion 5,229, Agent 4,774, ScheduleWakeup 4,692. Each deferred tool
loaded later adds its schema (this session grew to 21 tools, 96,359 bytes,
with Monitor 7,891, SendMessage 6,261, TaskStop and WebSearch).

The hooks run again on `/clear` and compaction (superpowers:
`startup|clear|compact`; ponytail 5.3.3, installed now:
`startup|resume|clear|compact`, its `hooks/claude-codex-hooks.json`).

The advisor (`advisorModel` "fable" in settings.json) costs three things: its
tool schema (92 bytes), its instructions (2,054, in the session and every
spawn) and, per call, the whole transcript sent to the advisor model, a cost
outside this context that the transcript does not record.

### Claude Code, per subagent spawn

| Item                       | implementer | reviewer   | Note                                                                                   |
| -------------------------- | ----------- | ---------- | -------------------------------------------------------------------------------------- |
| Agent body (system prompt) | 3,450       | 2,910      | the implementer's maintainer comment (`<!-- ... -->`) is sent too                      |
| Tool schemas               | 53,251 (11) | 51,588 (9) | Artifact 36,933 and Agent 4,774 in each; `disallowedTools` drop Edit and Write (1,663) |
| Skill listing              | 19,995      | 19,995     | the same 57 skills as the session                                                      |
| Agent listing              | 6,165       | 6,165      |                                                                                        |
| Deferred tool names        | 1,020       | 1,007      |                                                                                        |
| Advisor instructions       | 2,054       | 2,054      |                                                                                        |
| Instructions               | 15,331      | 15,331     | the same files as the session                                                          |
| ponytail `SubagentStart`   | 2,861       | 0          | `PONYTAIL_SUBAGENT_MATCHER=^implementer$`; the hook's own output is 2,860              |
| Preloaded skills           | 13,446      | 0          | superpowers TDD 9,755 and verification-before-completion 3,691                         |
| Total                      | 117,573     | 99,050     | ~29,400 and ~24,800 tokens before the brief                                            |

This session's subagents, as the orchestrator's task notifications reported
them: implementers ~90k–215k tokens, reviewers ~90k–125k. The fixed part above
is an eighth to a third of an implementer's and a fifth to a quarter of a
reviewer's.

### Codex

`~/.codex/AGENTS.md` is generated by `codex/agents-md.nix` (X1,
2026-11-30): 5,319 bytes, ~1,330 tokens (3,306 before), every session; the
part picked from `personal.md` is 2,629 bytes, half of it. It is Codex's own
rules (`codex/rules.md`: project files first, local work and the OpenAI
authorization, secrets, the read-only reviewer under `claude-codex-review`,
which lifts the rules below), then bullets picked from `personal.md`
(Language; Stack's dev-shell bullet without the editor sentence and its license bullet; Deciding's
ADR for hard-to-reverse choices and "ask me only about"; Knowledge's "the
project holds itself" and "every project describes itself"; Code with the module rule
shortened to its first sentence; Done and Data whole), then `machine.md` and
`jail.md` verbatim. Left out as Claude Code's: the lead and
`/consult-codex`, the factory and grill-me, auto memory, the personal vault; left out as terse: "inside a
goal you decide" and `.nvim.lua` (Codex had the `.nvim.lua` sentence before). `personal.md` is read
as Markdown blocks by the parser opencode uses (`markdown-blocks.nix`); a
section, key or cut phrase that no longer matches fails the evaluation, and
`claude-generic-test` checks the generated text: its blocks, the shared
facts verbatim, no language name, no Claude Code tool name.

### opencode with Qwen

Generated by `opencode/from-claude.nix` from Claude Code's files (bytes as
`agents-context` gives them after G-21 W1, 2026-12-01):

| File                                | Bytes  | ~Tokens | Loaded                          |
| ----------------------------------- | ------ | ------- | ------------------------------- |
| `opencode/AGENTS.md`                | 7,031  | 1,757   | every session, every subagent   |
| `opencode/agents/implementer.md`    | 8,083  | 2,021   | per spawn                       |
| `opencode/agents/reviewer.md`       | 3,394  | 849     | per spawn                       |
| `opencode/agents/ux-reviewer.md`    | 15,078 | 3,770   | per spawn                       |
| `opencode/skills/factory/SKILL.md`  | 15,854 | 3,964   | when the factory runs           |
| `opencode/skills/grill-me/SKILL.md` | 2,868  | 717     | in the factory's planning stage |

The "In opencode" note is only in `AGENTS.md`, and Claude-only lines are
removed, not negated (Q1, ADR 0011). All six together are ~52 KB, ~13,100
tokens; `checks.opencode` keeps what one session loads within a fifth of the
configured 65,536-token context.

## Per plugin: cost and verdict proposal

The baseline's proposals; C1 and W1 decided them (next sections). Per factory item = one session's share plus one implementer and one reviewer
spawn (listings and instructions repeat in each).

| Plugin                                        | Session                                        | Per implementer / reviewer spawn | Per item | Proposal                           |
| --------------------------------------------- | ---------------------------------------------- | -------------------------------- | -------- | ---------------------------------- |
| superpowers                                   | listing 2,891 (15 skills) + hook 3,417 = 6,308 | 2,891 + preloaded 13,446 / 2,891 | 25,536   | cut skills, or replace (below)     |
| ponytail                                      | listing 1,750 (6) + hook 3,231                 | 1,750 + 2,860 / 1,750            | 11,341   | keep, cut 2 skills                 |
| frontend-slides                               | listing 347                                    | 347 / 347                        | 1,041    | keep (cheap) or opt-in per project |
| rust-analyzer-lsp, typescript-lsp, csharp-lsp | 0 (the LSP tool is deferred)                   | 0                                | 0        | done: opt-in (G-20 P3b)            |
| impeccable                                    | 0 (off; projects enable it)                    | 0                                | 0        | keep opt-in                        |
| Playwright MCP                                | 880 of deferred names                          | 880 / 880                        | ~2,600   | keep                               |
| graphify                                      | `CLAUDE.md` 227; skill `user-invocable-only`   | 227 / 227                        | 681      | keep                               |

- **superpowers.** Used: `test-driven-development`, `systematic-debugging`,
  `verification-before-completion` (implementer).
  Replaced by the factory (its SKILL.md says so): `brainstorming` (by
  `grill-me`), `writing-plans`, `using-git-worktrees`,
  `subagent-driven-development`, `finishing-a-development-branch`; with them
  `executing-plans` and `requesting-code-review`, which the factory's reviewer
  replaces. The personal rules name `grill-me`, not `brainstorming`, for planning with the user. The listing
  lines of those seven are 1,216 bytes; the larger cost is the hook: 3,417
  bytes of `using-superpowers` every start, clear and compaction, telling the
  model to invoke a skill on a 1% chance, and each invocation reads 6–20 KB.
  The preloaded TDD skill carries TypeScript code and `npm test`
  (`test-driven-development/SKILL.md:76,95,118,135,151`) into every
  implementer. Proposal: hide the replaced skills (`user-invocable-only`
  keeps `/brainstorming`), and in C1/Q1 weigh replacing the plugin by three
  own, generic skills (test-first, debugging, verify before reporting) that
  Q1 needs anyway as numbered procedures for Qwen: that drops the hook, the
  listing and the language examples (~25 KB per item) at the price of
  upstream updates.
- **ponytail.** Its rules are the implementer's coding style and
  `/ponytail-review` and `/ponytail-audit` are the chosen review paths.
  Proposal: keep; `ponytail-gain` and `ponytail-help` to `user-invocable-only`
  (355 bytes). `PONYTAIL_MAP=0` would save the map (370 bytes here); keep it,
  it serves "reuse first".
- **Language servers.** No context cost, but three language-specific plugins
  and their binaries (`claude-code/default.nix`, `plugins` and `home.packages`) were global.
  The Generic line wants language tooling from the projects: move them to
  `optInPlugins` and the projects' `.claude/settings.json` and dev shells
  (ADR 0010 already brings language servers from the dev shell). Done in
  G-20 P3b.
- **Not plugins, but the largest items:** the built-in Artifact tool's schema
  is 36,933 bytes (~9,200 tokens) in the session and every implementer and
  reviewer spawn, a third of a spawn's fixed cost, and no implementer or
  reviewer has called it (implementers do call `Agent`: smoke tests, web
  fetches). `disallowedTools` removes a
  tool's schema from a spawn (measured: the reviewer's Edit and Write are
  gone). Proposal for W1: add `Artifact` to both agents' `disallowedTools`
  (from-claude.nix then needs a mapping for it: it throws on an unknown
  tool). Bundled skills: 8,683 bytes of listing; `schedule` (cloud agents)
  and `claude-in-chrome` contradict local first and are candidates for `off`,
  if `skillOverrides` reaches bundled skills (unverified; it reaches the user
  skill `graphify`, absent from the listing). (C1: tested, see Switches.)

### After C1: what was cut, what stayed

Decided and applied 2026-11-30 (G-21 C1). Measured where a measurement
exists without a switch; the rest is computed from the baseline's rows and
marked so. The `session`/`spawn` rows of `agents-context` need a switch and a
new session; W1 measured them without one (After W1).

| Plugin or item               | Decision                                                                                                                                          | Cost now (session / per spawn)                               |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------ |
| superpowers                  | off (`optInPlugins`); own `test-first`, `debugging`, `verify` skills instead (ADR 0012)                                                           | 0; own skills: listing 446, implementer preload ~2,876       |
| Artifact tools               | `disallowedTools: Artifact, ArtifactComments, ArtifactData` in implementer, reviewer, ux-reviewer                                                 | session unchanged; spawn −36,933 schemas, −30 deferred names |
| Bundled skills               | `simplify` (overlaps `/ponytail-review`), `schedule` (cloud agents), `claude-in-chrome` (Playwright is the browser driver): `user-invocable-only` | −1,119 listing, session and spawn                            |
| ponytail                     | kept: the implementer's coding style, `/ponytail-review` and `/ponytail-audit`; `ponytail-gain`/`-help` cannot be hidden (plugin skills)          | 1,750 + 3,231 / 1,750 (+ 2,860 implementer)                  |
| frontend-slides              | kept: the only deck tool, cheap                                                                                                                   | 347 / 347                                                    |
| Playwright MCP               | kept: the web UI driver (implementer, ux-reviewer)                                                                                                | 880 deferred names / 880                                     |
| graphify                     | kept, `user-invocable-only`                                                                                                                       | 227 / 227                                                    |
| language servers, impeccable | opt-in per project (G-20 P3b)                                                                                                                     | 0                                                            |

Before and after, bytes:

| Item                                 | Before  | After   | How                                                                                                      |
| ------------------------------------ | ------- | ------- | -------------------------------------------------------------------------------------------------------- |
| Session: skill listing               | 19,995  | 16,431  | probe −2,636 (superpowers −2,891, own skills +446, `simplify` −191); `schedule`, `claude-in-chrome` −928 |
| Session: hook context                | 7,345   | 3,928   | probe: superpowers' `SessionStart` gone (−3,417)                                                         |
| Session before the first prompt      | 141,925 | 134,944 | computed: the two rows above                                                                             |
| Spawn: tool schemas, implementer     | 53,251  | 16,318  | computed: Artifact 36,933                                                                                |
| Spawn: tool schemas, reviewer        | 51,588  | 14,655  | computed                                                                                                 |
| Spawn: deferred tool names           | ~1,020  | ~990    | computed: `ArtifactComments`, `ArtifactData`                                                             |
| Spawn: preloaded skills, implementer | 13,446  | ~2,876  | `test-first` 1,576 + `verify` 1,078 + the 222 bytes of wrapping the baseline showed                      |
| Spawn: implementer total             | 117,573 | ~66,476 | computed: tools, deferred names, listing, preload                                                        |
| Spawn: reviewer total                | 99,050  | ~58,523 | computed: tools, deferred names, listing                                                                 |
| `agents-context` `plugin` rows       | 21,865  | 15,557  | measured, scratch claude dirs (below)                                                                    |
| `agents-context` `user` skills       | 772     | 1,218   | measured; the script also counts `grill-me`, which `disable-model-invocation` keeps out of the listing   |

How: `claude -p hi` in a scratch `CLAUDE_CONFIG_DIR` and `HOME` (the real
`settings.json` with the change applied, `plugins/` linked, the repository's
skills), a dummy API key and `ANTHROPIC_BASE_URL` on a local listener that
saved the request; its message text (hook context and listings) went from
31,500 to 25,404 bytes: listing −2,636, hook context −3,460 (superpowers'
3,417 bytes of text plus 43 of Claude Code's framing around it). That session runs without claude.ai login, so it has
no Artifact tool and no `schedule` or `claude-in-chrome`; their sizes come
from a factory spawn's transcript (`Artifact` 36,933; listing lines 381 and
547); that their overrides work is read from the resolver (the same path as
`simplify`), not seen. `agents-context --claude-dir` on the same two scratch dirs gave the
`plugin` and `user` rows.

### After W1: skills and agents reviewed, measured without a switch

Reviewed 2026-12-01 (G-21 W1) for token use and clarity: cut what the spawn
already has from its preloaded skills or the personal rules, and stale or
vague lines; every rule that changes behaviour stays. Bytes per file:

| File                                                                  | C1     | W1     | What changed                                                                                                                                                                                                                                                                                                                        |
| --------------------------------------------------------------------- | ------ | ------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `agents/implementer.md`                                               | 2,808  | 2,627  | maintainer comment (sent to the model) to docs/claude-code.md; "new behavior gets tests" and the ADR line: `test-first` and the personal rules carry them                                                                                                                                                                           |
| `agents/ux-reviewer.md`                                               | 15,832 | 15,417 | description (listed in every session) 849 → 434 bytes; body unchanged                                                                                                                                                                                                                                                               |
| `skills/factory/SKILL.md`                                             | 10,496 | 10,310 | the superpowers paragraph only for projects that turn it on; its own "Local only" line is gone, so local first follows `personal.md` (a project's CLAUDE.md can allow remotes); its stop-early list points at `personal.md`'s "Ask me only about", which adds readings of a goal that lead to different results as a reason to stop |
| `skills/consult-codex/SKILL.md`                                       | 3,039  | 2,251  | numbered rules; the lead text the personal rules already give is gone                                                                                                                                                                                                                                                               |
| `agents/reviewer.md`, `skills/{test-first,verify,debugging,grill-me}` | 7,318  | 7,318  | reviewed, unchanged: nothing in them repeats what their spawn already holds                                                                                                                                                                                                                                                         |

Measured: `claude -p` in a scratch `CLAUDE_CONFIG_DIR` and `HOME` (the
deployed `settings.json` with the repository's merged over it, superpowers,
impeccable and the language servers off, the worktree's agents, skills and
rules, plugins linked; `~/.claude` untouched) against a local fake API
(`factory/logs/W1-probe/`) that answers the first request with two `Agent`
calls, `implementer` and `reviewer`, and everything else with "ok"; then
`agents-context --claude-dir <scratch> --session <its transcript>`. The same
run with C1's files gives the C1 column. The scratch session has no claude.ai
login (no Artifact tool and the login-only parts) and an empty project (no
project `CLAUDE.md`, no hook context recorded in the session rows), so only
like rows are compared with A1; the totals are of these rows only.

| Row                                         | A1 (transcript) | C1 (probe) | W1 (probe) |
| ------------------------------------------- | --------------- | ---------- | ---------- |
| Session: skill listing                      | 19,995          | 14,916     | 14,916     |
| Session: agent listing, own agents' lines   | 519             | 1,569      | 1,154      |
| Spawn implementer: system prompt            | 3,450           | 4,200      | 4,019      |
| Spawn implementer: tool schemas             | 53,251 (11)     | 16,345 (9) | 16,345 (9) |
| Spawn implementer: skill listing            | 19,995          | 14,916     | 14,916     |
| Spawn implementer: deferred tool names      | 1,020           | 87         | 87         |
| Spawn implementer: advisor                  | 2,054           | 2,054      | 2,054      |
| Spawn implementer: ponytail `SubagentStart` | 2,861           | 2,861      | 2,861      |
| Spawn implementer: preloaded skills         | 13,446          | 2,817      | 2,817      |
| Spawn implementer: these rows               | 96,077          | 43,280     | 43,099     |
| Spawn reviewer: these rows (same kinds)     | 77,554          | 34,666     | 34,666     |

- Scratch values: the skill listing (14,916) and the deferred names (87) lack
  the login-only parts and Playwright's names; C1's computed 16,431 and ~990
  hold for a logged-in session, ~2,400 more per spawn than these rows.
- The agent listing is not in a spawn's first request; it arrives after the
  first tool call (seen in a real spawn). The own agents' lines grow over A1
  by ux-reviewer's (not deployed in A1), 635 bytes after W1's cut of 415, so
  the whole listing after a switch is larger than A1's own part, not smaller.
- The implementer spawn's system prompt is 4,019 here against A1's 3,450: the
  scratch session's own prompt differs (no login); the agent body is 181
  bytes smaller than C1's.
- Instructions (`CLAUDE.md`, rules, `MEMORY.md`) are not in these rows; the
  switch adds `machine.md` (1,166) and `personal.md`'s growth (5,369 against
  A1's deployed 4,742).
- Computed after a switch, from C1's computed totals: session 134,944 + 635
  (listing) + 1,166 + 627 (rules) = ~137,400 against A1's 141,925;
  implementer spawn ~66,476 − 181 + 635 + 1,166 + 627 = ~68,700 against
  117,573; reviewer ~58,523 + 2,428 = ~61,000 against 99,050.
- `agents-context` `plugin` rows: 15,557 (as C1), `user` 1,218.
- Preload: the implementer spawn's debug log has `[Agent: implementer]
Preloaded skill 'test-first'` and `'verify'`
  (`factory/logs/W1-preload.log`), and its first request holds both texts.

Smokes (the U4 method: the agent's body plus a brief in a file, run by a
`general-purpose` subagent of a real session, since `~/.claude` holds the
deployed, older agents):

- `ux-reviewer`, web, the planted-fault page (`ux-smoke/bad.html`): all four
  faults found as blocking (no visible focus, overflow at 375 px, the email
  field without a name, hint contrast 2.85:1), `verdict: fix`
  (`factory/logs/W1-smoke-ux-bad/`). The fixed page (`ux-smoke/good.html`): no
  blocking finding, one note (no confirmation after subscribing), `verdict: merge`
  (`factory/logs/W1-smoke-ux-good/`). Terminal and desktop not rerun: their
  sections are unchanged.
- `implementer` (new, no earlier implementer smoke exists): a scratch shell
  repository, item "`greet.sh NAME` prints `hello, NAME`; no name: usage on
  stderr, exit 2". Two commits, each test watched red first (exit 127, then
  "expected exit 2, got 0": `factory/logs/W1-impl-smoke-red{1,2}.log`), Check
  green, report within 15 lines; checked by rerunning the Check and both
  commands.
- `reviewer`: unchanged, no smoke (none existed).

### Switches: what exists

- **`skillOverrides`** (settings, keyed by skill name; `on`, `name-only`,
  `user-invocable-only`, `off`): the schema text in the 2.1.329 bundle reads
  "Per-skill listing overrides keyed by skill name. "name-only" lists the skill
  without its description; "user-invocable-only" hides it from the model but
  keeps /name; "off" hides it from both." Tested (C1): a `claude -p` session with
  a scratch `CLAUDE_CONFIG_DIR` and `HOME`, a dummy API key and
  `ANTHROPIC_BASE_URL` on a local listener that saves the request (nothing
  leaves the machine, `~/.claude` untouched). User and bundled skills obey it
  (`simplify` gone, `loop` name-only); plugin skills ignore it under the
  qualified and the bare key (`superpowers:brainstorming`, `writing-plans`,
  `ponytail:ponytail-help`, `save` all still listed), as the resolver reads
  (`source === "plugin"` is looked up only under synced-skill names). The same
  probe showed a plugin missing from `enabledPlugins` is off.
- **Plugin hooks:** no per-plugin switch found. The bundle has
  `disableAllHooks` ("Disable all hooks and statusLine execution: the hooks
  defined in settings files and by installed plugins") and, in managed
  settings only, `allowManagedHooksOnly`. Per plugin there are only the
  plugins' own environment switches: ponytail `PONYTAIL_DEFAULT_MODE=off`
  (no rules at all), `PONYTAIL_MAP=0`, `PONYTAIL_SUBAGENT_MATCHER`
  (`hooks/ponytail-config.js`, `ponytail-activate.js`,
  `ponytail-subagent.js`);
  superpowers none
  (`hooks/session-start` always injects).
- **Pinning:** a marketplace's GitHub source takes `ref` ("Git branch, tag or
  full commit id", bundle schema). At the baseline none of ours set one.
  Since then the three third-party marketplaces (ponytail, impeccable,
  frontend-slides) are held at a full commit id (`rev` in `marketplaces`,
  `claude-code/default.nix`, written as `ref`); the built-in
  `claude-plugins-official` is not pinned, so a fresh install gets its
  plugins' current version. A plugin already installed from a newer commit
  stays as it is (docs/claude-code.md). The nixpkgs wrapper exports
  `DISABLE_AUTOUPDATER=1` and `FORCE_AUTOUPDATE_PLUGINS=1`;
  `known_marketplaces.json` had no `autoUpdate`, and every plugin's
  `lastUpdated` equalled its `installedAt`, so no automatic update was seen.
  Whether plugins would update on their own is unverified.

## Language names in the shared texts

The Generic line: shared rules, agents and skills name no programming
language, framework or language tool. Found (2026-11-30):

| Where                                                      | Line(s)                                                     | Text                                                         |
| ---------------------------------------------------------- | ----------------------------------------------------------- | ------------------------------------------------------------ |
| `claude-code/personal.md`                                  | 15                                                          | "Main: C# / .NET, Rust, Nix."                                |
| `claude-code/personal.md`                                  | 17                                                          | `dotnet tool install -g`, `cargo install`, `npm -g`          |
| `claude-code/personal.md`                                  | 93–94                                                       | `dotnet build`/`dotnet test`, `cargo clippy`/`cargo test`    |
| `claude-code/skills/factory/SKILL.md`                      | 31                                                          | example "web app, `npm run dev`, http://localhost:5173"      |
| `claude-code/agents/ux-reviewer.md`                        | 91, 112                                                     | `js` snippets (Playwright's `browser_evaluate` code)         |
| `claude-code/agents/ux-reviewer.md`                        | 141–144                                                     | GTK 3/4, libadwaita, Qt, Avalonia, Electron, Chromium        |
| `claude-code/default.nix`                                  | 33–36, 259–261                                              | the three language-server plugins and their binaries, global |
| generated `opencode/AGENTS.md`                             | 15, 17, 93–94                                               | the `personal.md` lines                                      |
| generated `opencode/skills/factory/SKILL.md`               | 53                                                          | the factory example                                          |
| generated `opencode/agents/ux-reviewer.md`                 | 113, 134, 163–166                                           | the `ux-reviewer.md` lines                                   |
| superpowers `test-driven-development/SKILL.md` (preloaded) | 76, 95, 97, 118, 135, 151, 173, 187–188, 261, 270, 275, 286 | TypeScript code, jest, `npm test`, `pytest`, `cargo test`    |

All of these but the ux-reviewer's lines are gone (G-20 P3b; the superpowers
lines with the plugin, C1, ADR 0012): the rules now say the project's CLAUDE.md, AGENTS.md and docs name its
language, tools and commands; the three plugins stay only in `optInPlugins`,
their servers come from the projects. `checks.scripts` (`claude-generic-test`)
fails on a language name in Claude Code's and Codex's shared texts and
settings, with `checks.opencode`'s word list and exemption.

Decided (G-20 P3b; not a project's language, but named), they stay:

- Nix, the machine's package manager: `personal.md` (Stack: the dev shell,
  NixOS and nix-ld; the module rule: "in Nix: options with types and
  descriptions"; Done: `nix flake check`), `machine.md` throughout,
  `skills/consult-codex`
  ("complex Nix behavior"), and the same lines in the generated opencode and
  Codex rules. The dev shell and `machine.md` are facts about this machine
  (every project has a Nix dev shell); in the module rule, the gate list and
  consult-codex Nix is a language detail, but of every project (each has a
  flake), so it stays.
- Neovim's `.nvim.lua` (`personal.md` Stack, generated
  `opencode/AGENTS.md`): the editor's project file, not a language; a
  machine fact.
- The ux-reviewer's toolkits and `js` snippets: the GUI frameworks are what
  `ux-drive` can drive (facts about the driver), the snippets are code for
  Playwright, the web driver; both are driver details, not project languages.
  They stay here (W1: the snippets are what the agent runs, the toolkit
  line is what it may claim; moving them out would only add a read).
- "panics" (`personal.md` Code, generated `opencode/AGENTS.md`), a Rust and
  Go word in "no exceptions or panics as control flow": the general term
  for an abort, as "exceptions" is; it stays.
- Playwright, a UI driver: the implementer's and ux-reviewer's Drivers, the
  factory skill's UI line and its UI review step. It is one of several
  drivers next to `ux-drive`; not a language.

The deployed `hm_personal.md` carries the old Stack and Done lines until
the next switch.

## Overlaps and one path per job

Review paths today:

| Path                                    | Size (listing / file)         | What it does                                          |
| --------------------------------------- | ----------------------------- | ----------------------------------------------------- |
| `reviewer` agent (own)                  | 308 / 1,546                   | factory item against its criteria, read-only          |
| `ux-reviewer` agent (own)               | ~430 / 15,417                 | the UI of a factory item                              |
| `/ponytail-review`                      | 399 / 5,143                   | a change, the code it touches, "is every line needed" |
| built-in `/code-review`                 | 1,217 / bundled               | correctness bugs of a diff or branch, effort levels   |
| superpowers `requesting-code-review`    | 146 / 2,974 + reviewer prompt | dispatches a reviewer subagent                        |
| `/consult-codex` (own)                  | 247 / 2,251                   | a second model, read-only                             |
| built-in `/security-review`             | 91 / bundled                  | security of the pending changes                       |
| `/ponytail-audit`, built-in `/simplify` | 374, 189                      | whole repo / cleanups applied                         |

Recommendation, one per job:

- A factory item: `reviewer` (+ `ux-reviewer` for UI); nothing else.
- A change by hand, before committing: `/ponytail-review`.
- A deep or risky branch: built-in `/code-review` at a chosen level, plus
  `/security-review` when it touches a trust boundary.
- An independent second model: `/consult-codex`.
- The whole repo: `/ponytail-audit`.
- Cut (C1): superpowers `requesting-code-review` with the plugin (ADR 0012);
  `/simplify` hidden from Claude, still yours to type. Since then
  `/code-review` and `/security-review` are hidden from Claude too
  (`skillOverrides` in `claude-code/settings.json`; `/ponytail-review` is
  Claude's review path), so the two "deep or risky branch" paths above are
  yours to type. The table is "Use this one" in docs/claude-code.md.

Planning paths: the factory (goal → items → implementer/reviewer), superpowers
`brainstorming`, `writing-plans`, `executing-plans`,
`subagent-driven-development`, `dispatching-parallel-agents`, built-in plan
mode and the `Plan` agent. Recommendation: the
factory only when the user asks for it by name (the personal rules, since
2026-12-06), otherwise direct work or built-in plan mode, `grill-me` (the factory's planning
stage) only when the user asks. Applied (C1): plugin skills cannot be hidden
(Switches), so superpowers is off as a whole (ADR 0012).
