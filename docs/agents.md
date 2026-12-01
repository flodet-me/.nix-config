# Coding agents: what loads, what it costs

What enters the model's context in each of the three harnesses (Claude Code,
Codex, opencode with Qwen), per session and per subagent spawn, with each
plugin's share, the rules for adding a plugin, the language names the shared
texts still carry, and the overlapping review and planning paths. Goal G-21
(`docs/goals.md`); this is its baseline (item A1), measured 2026-11-30 before
any change. Proposals here are proposals: C1, X1, Q1 and W1 decide and change.

Sizes are bytes; tokens are estimated as bytes / 4 (no tokenizer was run).

## How it was measured

`agents-context` (`scripts/agents-context/`, in the dev shell, or
`nix run .#agents-context -- ...`) is read-only and prints one row per item,
tab-separated: scope, item, bytes, ~tokens. Run it from the repository root:

```sh
agents-context                                 # newest session transcript of $PWD's project
agents-context --session ~/.claude/projects/<project>/<id>.jsonl
agents-context --claude-dir /some/other/.claude
```

- `plugin`: each enabled plugin's skill listing lines and agent lines (from its
  `SKILL.md` and agent frontmatter, as Claude Code lists them) and the context
  its `SessionStart` and `SubagentStart` hooks add, for `implementer` and
  `reviewer`. The hooks really run, in `$PWD`, with the settings' `env` and
  `CLAUDE_CONFIG_DIR` and `HOME` in a scratch directory, so nothing in
  `~/.claude` or `~` changes. These rows list an agent as its frontmatter
  gives it; Claude Code's own listing adds the agent's tools, so the
  transcript's lines are longer (claude-obsidian's agents: 942 here, 1,032
  there).
- `user`: the skills in `~/.claude/skills` the model sees (`skillOverrides`
  `off` and `user-invocable-only` are not listed).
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

Two caveats for comparing runs:

- The transcript shows the deployed state, the `repo` rows the checkout. On
  2026-11-30 they differ: the running `personal.md` is 4,742 bytes against
  5,205 in the repository, `machine.md` and `ux-reviewer.md` are not deployed
  yet, and `~/.codex/AGENTS.md` is 1,847 bytes against 3,306 generated. W1's
  after-measurement compares `plugin`, `user`, `repo`, `codex` and `opencode`
  rows without a switch, and `session`/`spawn` rows after one.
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

| Loads                      | Claude Code (2.1.329)                                                                   | Codex (0.171.0)                                        | opencode (Qwen3.8-27B)                                                     |
| -------------------------- | --------------------------------------------------------------------------------------- | ------------------------------------------------------ | -------------------------------------------------------------------------- |
| Global rules               | `~/.claude/CLAUDE.md` 227 (graphify), `rules/personal.md` 4,742, `rules/jail.md` 502    | `~/.codex/AGENTS.md`: 3,306 generated (1,847 deployed) | `opencode/AGENTS.md` 8,502 (personal + machine + jail + a 1.6 KB note)     |
| Project rules              | project `CLAUDE.md` + its `@AGENTS.md` (here 1,459 + 8,265), `MEMORY.md` 136            | project `AGENTS.md`                                    | project `AGENTS.md` only; the note tells it to read `CLAUDE.md`            |
| Skill listing              | 57 skills, 19,995: plugins 10,706 (their `plugin` rows: 10,718), bundled 8,683, own 606 | none                                                   | 2 skills (factory, grill-me)                                               |
| Agent listing              | 12 types, 6,165: built-in 4,603, claude-obsidian 1,032, own 519, 11 newlines            | none                                                   | 3 agents (implementer, reviewer, ux-reviewer)                              |
| Hook context per session   | 7,345: superpowers 3,417, ponytail 3,231, claude-obsidian 697                           | none                                                   | none                                                                       |
| Tool schemas               | 17 tools, 80,093 (Artifact alone 36,933); 30+ deferred tools as names only, 1,184       | built in                                               | built in; Playwright MCP through `execute`                                 |
| MCP                        | Playwright: 25 tools, deferred (880 of names); 20,874 of schemas only when loaded       | none                                                   | Playwright (Code Mode)                                                     |
| Per spawn: agent body      | implementer 3,450, reviewer 2,910 (system prompt as sent)                               | —                                                      | implementer 4,348, reviewer 3,163, ux-reviewer 17,446 (each with the note) |
| Per spawn: everything else | see below                                                                               | —                                                      | global rules again (opencode loads `AGENTS.md` for subagents too)          |
| Model limits               | `autoCompactWindow` 250,000                                                             | its own                                                | context 262,144, output 32,768 (`opencode/default.nix`)                    |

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
| Hook context (superpowers, ponytail, claude-obsidian)  | 7,345   | 1,836   |
| Total before the first prompt                          | 141,925 | ~35,500 |

Largest tools: Artifact 36,933, Workflow 5,674, SendFeedback 5,537,
AskUserQuestion 5,229, Agent 4,774, ScheduleWakeup 4,692. Each deferred tool
loaded later adds its schema (this session grew to 21 tools, 96,359 bytes,
with Monitor 7,891, SendMessage 6,261, TaskStop and WebSearch).

The hooks run again on `/clear` and compaction (superpowers and ponytail:
`startup|clear|compact`, claude-obsidian also on `resume` and `fork`).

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
(Language; Stack's dev-shell bullet without the editor sentence; Deciding's
ADR for hard-to-reverse choices and "ask me only about"; Knowledge's "the
project holds itself" and the brain inbox draft; Code with the module rule
shortened to its first sentence; Done and Data whole), then `machine.md` and
`jail.md` verbatim. Left out as Claude Code's: the lead and
`/consult-codex`, the factory and grill-me, the brain's vault and
`wiki-query`, auto memory, the personal vault; left out as terse: "inside a
goal you decide" and `.nvim.lua` (Codex had the `.nvim.lua` sentence before). `personal.md` is read
as Markdown blocks by the parser opencode uses (`markdown-blocks.nix`); a
section, key or cut phrase that no longer matches fails the evaluation, and
`claude-generic-test` checks the generated text: its blocks, the shared
facts verbatim, no language name, no Claude Code tool name.

### opencode with Qwen

Generated by `opencode/from-claude.nix` from Claude Code's files (bytes as
`nix eval` of `from-claude.nix` gives them, G-22 R1, 2026-11-30):

| File                                | Bytes  | ~Tokens | Loaded                          |
| ----------------------------------- | ------ | ------- | ------------------------------- |
| `opencode/AGENTS.md`                | 7,031  | 1,757   | every session, every subagent   |
| `opencode/agents/implementer.md`    | 8,150  | 2,037   | per spawn                       |
| `opencode/agents/reviewer.md`       | 3,374  | 843     | per spawn                       |
| `opencode/agents/ux-reviewer.md`    | 15,473 | 3,868   | per spawn                       |
| `opencode/skills/factory/SKILL.md`  | 15,940 | 3,985   | when the factory runs           |
| `opencode/skills/grill-me/SKILL.md` | 2,868  | 717     | in the factory's planning stage |

The "In opencode" note is only in `AGENTS.md`, and Claude-only lines are
removed, not negated (Q1, ADR 0011). All six together are ~53 KB, ~13,200
tokens; `checks.opencode` keeps what one session loads within a fifth of the
configured 65,536-token context.

## Per plugin: cost and verdict proposal

Per factory item = one session's share plus one implementer and one reviewer
spawn (listings and instructions repeat in each).

| Plugin                                        | Session                                          | Per implementer / reviewer spawn | Per item | Proposal                           |
| --------------------------------------------- | ------------------------------------------------ | -------------------------------- | -------- | ---------------------------------- |
| superpowers                                   | listing 2,891 (15 skills) + hook 3,417 = 6,308   | 2,891 + preloaded 13,446 / 2,891 | 25,536   | cut skills, or replace (below)     |
| claude-obsidian                               | listing 5,730 (15) + agents 942 (3) + hot.md 697 | 6,672 / 6,672                    | 20,713   | cut skills                         |
| ponytail                                      | listing 1,750 (6) + hook 3,231                   | 1,750 + 2,860 / 1,750            | 11,341   | keep, cut 2 skills                 |
| frontend-slides                               | listing 347                                      | 347 / 347                        | 1,041    | keep (cheap) or opt-in per project |
| rust-analyzer-lsp, typescript-lsp, csharp-lsp | 0 (the LSP tool is deferred)                     | 0                                | 0        | done: opt-in (G-20 P3b)            |
| impeccable                                    | 0 (off; projects enable it)                      | 0                                | 0        | keep opt-in                        |
| Playwright MCP                                | 880 of deferred names                            | 880 / 880                        | ~2,600   | keep                               |
| graphify                                      | `CLAUDE.md` 227; skill `user-invocable-only`     | 227 / 227                        | 681      | keep                               |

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
- **claude-obsidian.** The largest plugin listing, in the session and every
  spawn. The personal rules let the model query the brain
  (`/claude-obsidian:wiki-query`) and write inbox drafts by hand, and forbid
  `save` and `wiki-ingest`; `autoresearch` and `defuddle` reach the web (local
  first). Proposal: keep the plugin (the vault's tooling and hot.md), hide
  every skill but `wiki-query` from the model (`user-invocable-only`, ~5,360
  bytes less per session and spawn), and its three agents if a switch for
  plugin agents exists (none found).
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
new session: W1 measures them.

| Plugin or item               | Decision                                                                                                                                                                       | Cost now (session / per spawn)                               |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------ |
| superpowers                  | off (`optInPlugins`); own `test-first`, `debugging`, `verify` skills instead (ADR 0012)                                                                                        | 0; own skills: listing 446, implementer preload ~2,876       |
| Artifact tools               | `disallowedTools: Artifact, ArtifactComments, ArtifactData` in implementer, reviewer, ux-reviewer                                                                              | session unchanged; spawn −36,933 schemas, −30 deferred names |
| Bundled skills               | `simplify` (overlaps `/ponytail-review`), `schedule` (cloud agents), `claude-in-chrome` (Playwright is the browser driver): `user-invocable-only`                              | −1,119 listing, session and spawn                            |
| claude-obsidian              | kept: the brain (hot.md, `wiki-query` in the personal rules) and your own `/save`, ingest, lint; no switch hides its other skills (tested, below), so `personal.md` rules them | 5,730 + 942 + 697 / 6,672                                    |
| ponytail                     | kept: the implementer's coding style, `/ponytail-review` and `/ponytail-audit`; `ponytail-gain`/`-help` cannot be hidden (plugin skills)                                       | 1,750 + 3,231 / 1,750 (+ 2,860 implementer)                  |
| frontend-slides              | kept: the only deck tool, cheap                                                                                                                                                | 347 / 347                                                    |
| Playwright MCP               | kept: the web UI driver (implementer, ux-reviewer)                                                                                                                             | 880 deferred names / 880                                     |
| graphify                     | kept, `user-invocable-only`                                                                                                                                                    | 227 / 227                                                    |
| language servers, impeccable | opt-in per project (G-20 P3b)                                                                                                                                                  | 0                                                            |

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
  `ponytail-subagent.js`); claude-obsidian `CLAUDE_OBSIDIAN_SESSION_CONTEXT`
  (`claude_obsidian/hook_adapter.py`); superpowers none
  (`hooks/session-start` always injects).
- **Pinning:** a marketplace's GitHub source takes `ref` ("Git branch, tag or
  full commit id", bundle schema); none of ours sets one, so an install takes
  the branch head. The nixpkgs wrapper exports `DISABLE_AUTOUPDATER=1` and
  `FORCE_AUTOUPDATE_PLUGINS=1`; `known_marketplaces.json` has no
  `autoUpdate`, and every plugin's `lastUpdated` equals its `installedAt`, so
  no automatic update was seen. Whether plugins would update on their own is
  unverified.

## Rules for adding a plugin

1. **Local only.** Nothing that needs an online service, account or
   subscription at runtime, and nothing that sends data to a third party
   (docs/claude-code.md, "Local first").
2. **Pinned.** The marketplace source names a commit (`ref`), raised on
   purpose after reading the diff, like `graphifyVersion`.
3. **One job.** It does something no installed plugin, bundled skill or own
   skill does; overlapping skills are hidden or the plugin is not added. The
   job goes into the "Use this one" table in docs/claude-code.md.
4. **Measured cost.** Run `agents-context` before and after; its rows (listing,
   agents, hooks, per session and per spawn) go into the table above with the
   reason it is worth them.
5. **Hooks read before enabling.** Read every `hooks.json` entry and the script
   it runs: what it injects (bytes, on which events, into subagents too), what
   it writes, whether it reaches the network, and which switch turns it off.
6. **Language-specific plugins go to projects**, off globally (`optInPlugins`),
   on in the project's `.claude/settings.json`.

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
  They stay here; W1 may still move them into the drivers' docs.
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
| `reviewer` agent (own)                  | 308 / 1,504                   | factory item against its criteria, read-only          |
| `ux-reviewer` agent (own)               | — / 15,790                    | the UI of a factory item                              |
| `/ponytail-review`                      | 399 / 5,143                   | a change, the code it touches, "is every line needed" |
| built-in `/code-review`                 | 1,217 / bundled               | correctness bugs of a diff or branch, effort levels   |
| superpowers `requesting-code-review`    | 146 / 2,974 + reviewer prompt | dispatches a reviewer subagent                        |
| `/consult-codex` (own)                  | 247 / 3,039                   | a second model, read-only                             |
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
  `/simplify` hidden from Claude, still yours to type. The table is "Use this
  one" in docs/claude-code.md.

Planning paths: the factory (goal → items → implementer/reviewer), superpowers
`brainstorming`, `writing-plans`, `executing-plans`,
`subagent-driven-development`, `dispatching-parallel-agents`, built-in plan
mode and the `Plan` agent, claude-obsidian `think`. Recommendation: the
factory for anything needing more than one mergeable step (the personal rules
already say so), built-in plan mode for a small thing, `grill-me` (the factory's planning
stage) only when the user asks. Applied (C1): plugin skills cannot be hidden
(Switches), so superpowers is off as a whole (ADR 0012); `think` stays listed
with claude-obsidian.
