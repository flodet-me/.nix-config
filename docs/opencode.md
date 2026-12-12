# opencode with Qwen

[opencode](https://opencode.ai) is a second coding agent next to Claude Code.
It runs on one model, Qwen4-35B-A3B, from an OpenAI-compatible server that
this repository does not run. Use it when you want an agent on that model
instead of Claude. Its config also comes as plain files for Linux, macOS and
Windows: [portable/README.md](../portable/README.md).

Package: nixpkgs `opencode` (2.4.4 in the locked nixpkgs, `portable/VERSIONS`).
Module: `home/flodet/_shared/components/opencode`, on the workstations
(imported next to claude-code in `home/flodet/_shared/desktop.nix`).
Decisions: [ADR 0009](adr/0009-opencode-second-harness.md) (this agent and
setup), [ADR 0013](adr/0013-opencode-local-llama-server.md) (the portable
copy), [ADR 0014](adr/0014-opencode-qwen4.md) (Qwen4, client only).

## What you need

A running Qwen server that opencode can reach, by default at
`http://127.0.0.1:8080/v1`. What it must do: [The Qwen server](#the-qwen-server)
(untested against a real one).

## Use it

```sh
opencode                  # TUI in the current directory
opencode run "<prompt>"   # one prompt, answer on stdout
opencode models           # lists qwen/qwen4-35b-a3b, nothing else
```

`opencode models` reads only the config: it lists the model even when no
server runs (tried with `--standalone` and the portable config). To test the server, send a prompt:

```sh
opencode run "say hi"     # an answer from the model: the server works
```

Server on another address (the background service keeps the environment it
started with, so restart it):

```sh
export QWEN_BASE_URL=http://192.168.1.20:8080/v1
opencode service restart
```

After a switch that changed opencode, also run `opencode service restart`
([The background service](#the-background-service)).

## If something goes wrong

| You see                                                                                          | Probable cause                                                                              | What to do                                                                                                                                   |
| ------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| `retrying (attempt N): ECONNREFUSED: Unable to connect. Is the computer able to access the url?` | no server at `QWEN_BASE_URL` (default `127.0.0.1:8080`)                                     | start the server, or set `QWEN_BASE_URL`, then `opencode service restart`; `curl http://127.0.0.1:8080/v1/models` (your address) must answer |
| the same in a repository jail, with the server running on the host                               | `127.0.0.1` inside a jail is the jail's own loopback                                        | use a server on another address and set it in the project's `opencode.json` ([In a jail](#in-a-jail))                                        |
| a changed `QWEN_BASE_URL` or a new opencode has no effect                                        | the background service still runs with the old environment or binary                        | `opencode service restart`                                                                                                                   |
| `<tool_call>` or `<function=` as text in an answer                                               | the server does not parse Qwen's tool calls                                                 | the server must use the model's own chat template                                                                                            |
| `<think>` text in the answer                                                                     | the server does not split the thinking off as `reasoning_content`                           | fix the server's reasoning format                                                                                                            |
| an empty answer, and `opencode run` exits 0                                                      | thinking used up `max_tokens`                                                               | cap thinking on the server, or turn it off (`enable_thinking: false`, `reasoning_effort: "off"` in `opencode.json`)                          |
| a timeout before the first token                                                                 | a slow server on a cold long prompt                                                         | raise `headerTimeout` in `opencode.json`                                                                                                     |
| a context error (`exceeds the available context size`)                                           | the server runs less than the config's `context` (65536)                                    | give the server at least 65536 tokens in one slot                                                                                            |
| `Blocked by configuration policy`                                                                | the call is denied on purpose ([Permissions](#permissions))                                 | do it yourself, outside opencode                                                                                                             |
| `This non-interactive run cannot ask the user for permission ... Continue without this action`   | `opencode run` cannot answer an ask (a path outside the project, `webfetch`, a `.env` read) | run it in the TUI, or `opencode run --auto` where approving every ask is acceptable                                                          |

## How it works

The rest of this page is reference: for changing the config or debugging it.

### The background service

opencode 2 starts a background service (`opencode service status|stop`).
It can outlive the command that started it (seen after `opencode models`
followed by `opencode run`; the TUI was not tried). It keeps the environment
and binary it started with, hence `opencode service restart` after a switch
or a new `QWEN_BASE_URL`.

- It listens on 127.0.0.1 at a fixed port (49374), with a password.
- Its registration (address, pid): `~/.local/state/opencode/service.json`.
  Its settings and that password: `~/.config/opencode/service.json` (mode
  0600).
- A second HOME on the same machine cannot start its own while one runs (use
  `--standalone`).
- A running service is reused as it is. One started by an opencode without
  the wrapper (say `nix run nixpkgs#opencode`) runs without the wrapper's
  switches until `opencode service restart`.
- In a repository jail there is no background service ([In a jail](#in-a-jail)).

### Config

Nix writes the global config. Every file is a read-only link into the store:

| File                                          | From                                                                                                                                |
| --------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `~/.config/opencode/opencode.json`            | `settings` in `config.nix` (provider, model, policies, permissions, MCP)                                                            |
| `~/.config/opencode/AGENTS.md`                | the personal, machine and jail rules, `claude-code/{personal,machine,jail}.md` (the files Claude Code reads), plus an opencode note |
| `~/.config/opencode/agents/*.md`              | `implementer`, `reviewer`, `ux-reviewer` from `claude-code/agents/` ([Agents and skills](#agents-and-skills))                       |
| `~/.config/opencode/skills/factory/SKILL.md`  | `claude-code/skills/factory/SKILL.md`                                                                                               |
| `~/.config/opencode/skills/grill-me/SKILL.md` | `claude-code/skills/grill-me/SKILL.md` (the factory's planning stage)                                                               |
| `~/.config/opencode/skills/grill-me/LICENSE`  | `claude-code/skills/grill-me/LICENSE` (grill-me is adapted from MIT-licensed text)                                                  |

- opencode never writes these files in normal use. The only thing it writes
  into its config is a changed default shell, which then fails.
- The directory itself stays writable (for `service.json`); `agents/` and
  `skills/` are linked into it the same way.
- opencode also loads an `opencode.jsonc` there, which could change settings.
  So the agent may not edit anything in that directory (as Claude Code's own
  config is denied to Claude).
- Its state (sessions database, logs, snapshots) is in
  `~/.local/share/opencode`.

**Other config opencode reads.** Besides the global config, opencode always
reads `~/.agents` and, from the session's directory up, each project's
`opencode.json`, `AGENTS.md`, `.agents` and `.opencode` (agents, skills,
commands, plugins). Only `.claude` is switched off. A project config can
change settings, including the Qwen provider's address, but not lift a
global policy: the earliest-loaded file with a matching policy decides, and
the global one loads before every project file (from the loader,
`core/src/config.ts`, `config/plugin/policy.ts`).

**The wrapper.** Some switches exist only as environment variables. The
installed `opencode` is a wrapper (`wrapper.nix`) that sets them:

| Variable                                     | Effect                                                                                                                                                                                                                    |
| -------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `OPENCODE_DISABLE_MODELS_FETCH=1`            | no model catalog refresh from models.opencode.ai (the catalog bundled in the binary stays)                                                                                                                                |
| `OPENCODE_DISABLE_CLAUDE_CODE=1`             | no skills from `~/.claude` or a project's `.claude`                                                                                                                                                                       |
| `OPENCODE_DISABLE_FREE_MODELS=1`             | no hosted free models                                                                                                                                                                                                     |
| `OPENCODE_DISABLE_AUTOUPDATE=true`           | set by nixpkgs' own wrapper: no update check                                                                                                                                                                              |
| `QWEN_BASE_URL`, a default only              | the Qwen server's address, `http://127.0.0.1:8080/v1` unless the shell sets another ([The address and the model](#the-address-and-the-model))                                                                             |
| `GIT_*` of `claude-code/settings.json` `env` | every session (TUI, `!` commands, `run`, the background service) commits as the agent `Merge Goblin`, unsigned (`commit.gpgsign=false`), as Claude Code does; a running service takes it after `opencode service restart` |

### Agents and skills

The factory works under opencode as under Claude Code, from the same facts.
`from-claude.nix` generates opencode's files from Claude Code's
(`home/flodet/_shared/components/claude-code`), rendered for a small model:
what exists only in Claude Code is removed, numbered procedures are added
([ADR 0011](adr/0011-opencode-qwen-rendering.md)).

To change an agent, the factory skill or the rules, edit the Claude Code
file. The next switch regenerates both (then `opencode service restart`).
Preview without a switch:

```sh
nix eval --raw .#nixosConfigurations.desktop.config.home-manager.users.flodet.xdg.configFile.'"opencode/agents/reviewer.md"'.text
```

**Agents** (`agents/<name>.md`, opencode's V2 Markdown format): the
frontmatter is rebuilt, the body rendered.

- `description` stays as is; `mode: subagent` is added.
- `model: inherit` becomes `qwen/qwen4-35b-a3b`; any other model fails the
  evaluation.
- `maxTurns` becomes `steps`.
- `disallowedTools` becomes `permissions`: `Edit`, `Write`, `NotebookEdit`
  become `edit` denied. So `reviewer` and `ux-reviewer` are read-only:
  opencode does not even offer them `edit`, `write` or `patch`. An agent
  without denies gets `edit` allowed (`implementer`).
- Claude Code-only tools (`Artifact`, `ArtifactComments`, `ArtifactData`)
  are skipped: opencode has no such action.
- `skills` (the own `test-first` and `verify`) is replaced by the procedures
  below.
- A frontmatter key or tool name without a mapping fails the evaluation.
- Shell is not limited for the reviewers, as in Claude Code (their text says
  what they may run); a shell `ask` would be rejected in `opencode run`
  anyway.

**Skills**: `skills/factory/SKILL.md` and `skills/grill-me/SKILL.md`.
Frontmatter as is (`name`, `description`), body rendered. grill-me's
`disable-model-invocation` is dropped: opencode's factory loads it with the
`skill` tool, while Claude Code's reads it by path. `consult-codex` exists
only for Claude Code (Codex is authorized for Claude), so opencode has no
copy.

**Rules**: `AGENTS.md` is `personal.md`, `machine.md` and `jail.md`,
rendered, plus the note "In opencode". The note says: Bash is `shell`;
spawning an agent is the `subagent` tool; skills load with the `skill` tool;
Playwright MCP tools go through `execute`; a project's `CLAUDE.md` and
`.claude` agents and skills are read by hand; asks in `opencode run` are
rejected. The note is only here, since every session and subagent gets
`AGENTS.md`.

**Rendering** (every generated text): the body is read as Markdown blocks.
Each bullet, numbered item or paragraph has its wrapped lines joined into
one line (blank lines, headings, table rows, quotes, fenced and indented
code stay as they are), so a key does not depend on how the source wraps.
Then:

- `blocks` drops a block that contains a key (Codex consultation, the
  plugin-ranking rule, the superpowers paragraph of the factory,
  impeccable's audit step) or replaces it. A block that two keys hit fails
  the evaluation.
- `mapping` rewrites names and phrases:
  - `run_in_background` → the shell tool's `background: true`;
  - `SendMessage` → the `subagent` tool with the agent's `sessionID`;
  - "die at 10 minutes" → their timeout (2 minutes);
  - `.claude/agents/` → `.claude/agents/` or `.opencode/agents/`, skills
    likewise (opencode loads a project's `.opencode` ones; the note says to
    read the `.claude` ones by hand);
  - the Codex, superpowers, impeccable and `run` skill phrases inside kept
    bullets, and the factory's parallel items.
- HTML comments (notes for maintainers) are dropped, and no line ends in a
  space.

A key of `blocks` or `mapping` that its sources no longer contain fails the
evaluation. So a changed Claude Code file is noticed, and its rule is updated
in the same change.

**Procedures** (`opencode/qwen/*.md`), appended in place of the
`test-first`, `debugging` and `verify` skills that Claude Code's agents use.
Numbered steps, one action each, with stop conditions and an exact report
format:

- `test-first`: write the failing test, see it fail for the right reason,
  smallest code, rerun, clean up.
- `debugging`: reproduce, the first error, one hypothesis, smallest
  experiment, stop after 2 failed fixes.
- `verify`: run it now, quote the last lines, `not checked:` for the rest.
- `factory` and `grill` (below).

The implementer gets `test-first`, `debugging` and `verify`; the reviewer
`verify`; ux-reviewer none; the factory skill `verify` and `factory`;
grill-me `grill`. `grill`: the question format, rounds until no question is
left, confirm, then `Decisions:` in the goal's entry. In `opencode run`,
where a question is rejected, it takes the recommended answers as
Assumptions and reports the stage skipped.

**Factory, linear**: one item and one subagent at a time. The parallel
sentence is removed; ux-reviewer runs after the reviewer. `qwen/factory.md`
walks sections 1 to 7 as a numbered checklist (resume and status included)
with the stop-and-report points: a failed round is counted before the item
goes back to its implementer; an aborted rebase sends it back without a
merge. Its step 6 is the planning stage: run grill-me when the user asks,
otherwise offer it in one line and go on; in `opencode run` skip it and say
so. The checklist refers to the skill's sections and quotes their headings
and commands. A heading, command or restated limit the skill no longer
contains fails the evaluation (`qwen/grill.md` likewise against grill-me).

**How opencode runs them** (read from opencode 2.3's source,
`packages/core/src/tool/plugin/`):

- `subagent` (`agent`, `description`, `prompt`, optional `sessionID`)
  starts a child session with fresh context. It **always runs in the
  background**: the call returns at once, and the parent gets a `<subagent>`
  message each time the child goes idle. A call with the child's
  `sessionID` sends it a follow-up (the factory's "back to the same
  implementer"). A child gets the global `AGENTS.md` and the skills too.
  Depth is limited to 1 (`experimental.subagent_depth`): an implementer
  cannot spawn agents of its own. `opencode run` waits for its subagents
  before it exits.
- `shell` has `background: true` (no timeout, a notice when it ends); a
  foreground command has a 2-minute timeout. Checks and Gates run in the
  background, as under Claude Code.
- **Asks in `opencode run`**: nobody can answer, so every ask of the run's
  session and its subagents is rejected with the feedback "This
  non-interactive run cannot ask the user for permission ... Continue
  without this action", and questions are cancelled
  (`cli/src/run/noninteractive.ts`). `opencode run --auto` instead approves
  each ask once. Denies and policies hold either way. Here that rejects, in a
  run, any path outside the project (`external_directory`), `webfetch` and
  `.env` reads. A factory run that needs them runs in the TUI, or with
  `--auto` where approving every ask is acceptable.

**What differs from Claude Code**:

- no Codex consultation;
- no superpowers (the procedures instead), ponytail, impeccable or `run`
  skill;
- no `isolation` option (the factory makes its worktrees itself anyway);
- one model for everything;
- a project's `.claude` agents and skills (an agent override, a skill the
  `## Factory` Skills line names) are not loaded
  (`OPENCODE_DISABLE_CLAUDE_CODE`). The note tells the agent to read such a
  file and follow it, and to pass an override's text to the subagent.

### The Qwen server

This repository holds only the clients (opencode here, [pi](pi.md) next to
it). No model, inference server or hosting is installed or described here.
They need an OpenAI-compatible server for Qwen4-35B-A3B somewhere they can
reach; nothing here was tried against a real one. `checks.opencode` tests
opencode's side against a fake server that answers in llama.cpp's
`llama-server` dialect. What the server must do:

- answer the model id `qwen4-35b-a3b` in `/v1/models` and on
  `/v1/chat/completions`, without an API key;
- run at least the configured context (65536 tokens) in one slot;
- render requests with the model's own chat template, which reads
  `chat_template_kwargs` (below), and turn Qwen's `<tool_call>` output into
  OpenAI tool calls;
- stream the thinking separately as `reasoning_content`, not as `<think>`
  text in the answer;
- take `max_tokens` and the sampling fields `top_k` and `min_p`.

Its address, model id and context are in one file for both clients,
`home/flodet/_shared/components/qwen-server.nix`.

#### The address and the model

- opencode's only provider, `qwen`, defaults to `http://127.0.0.1:8080/v1`
  (`url` in `qwen-server.nix`, the one place it is set).
- The model id is `qwen4-35b-a3b`; the server must answer it in
  `/v1/models`. opencode's model is `qwen/qwen4-35b-a3b`, for sessions,
  titles (`agents.title`) and the agents. No API key.
- The home-manager config reads the address from `QWEN_BASE_URL`:
  `"baseURL": "{env:QWEN_BASE_URL}"`. opencode substitutes `{env:NAME}` when
  it loads a config, and an unset variable gives an empty string
  (`core/src/config/variable.ts:29`), so an empty `baseURL`. That is why the
  wrapper defaults the variable to `url`.
- The portable copy has the literal URL; change it there in
  `opencode.json`.
- `checks.opencode` runs the whole home-manager case through that variable,
  with the fake server on a non-default port.

#### What opencode sends

Read from opencode 2.3's source; asserted by `checks.opencode` against a fake
server that answers as llama-server does (`reasoning_content` deltas first,
tool calls split over chunks, `finish_reason: "tool_calls"`).

- **Thinking on, low effort** (ADR 0013): every request carries
  `chat_template_kwargs: {"enable_thinking": true, "reasoning_effort": "low", "preserve_thinking": false}`.
  These are switches of the model's own chat template, set in the model's
  `body` in `config.nix`, which opencode merges into each request body
  (`core/src/model-resolver.ts:303`). Off is `enable_thinking: false` with
  `reasoning_effort: "off"` there (the template raises an error on `false`
  with `low`), and the card's non-thinking sampling.
- **Earlier turns' thinking dropped**: opencode reads the streamed
  `reasoning_content` (`compatibility.reasoningField`) and sends it back with
  each assistant turn (a set `reasoningField` requires it). With
  `preserve_thinking: false` the template renders it only for the turns
  after the last user message (the current tool loop; tool results do not
  count as one) and drops it from older ones, so old thinking does not fill
  the 65536 context. Unset, the template keeps all of it.
- **No thinking variants**: `capabilities.reasoning` is `{supported: true}`
  with no `effort` list, so opencode makes no variants (`core/src/variant.ts`,
  `config/plugin/provider.ts`) and the TUI offers none. The default run's
  requests carry no top-level `reasoning_effort` (asserted; a picked variant
  is read from the source, not run), which would override the kwarg. Adding
  efforts there would create variants that send it. Qwen4's template accepts
  `xhigh`, `high` (its default), `low` and `off`; it raises an error on any
  other value, such as `medium`, and on `off` together with
  `enable_thinking: true`.
- **Sampling** from the model card for thinking: `temperature` 1.0, `top_p`
  0.95, `top_k` 20, `min_p` 0, in the same `body`. opencode sends no
  temperature of its own.
- **`max_tokens`** (`compatibility.maxTokensField`; opencode would send
  `max_completion_tokens` to a server it does not know): at most `output`,
  32768, less when the context has less room. Thinking counts against it: a
  write-up saw 8192 used up by thinking, and opencode then ended without an
  answer. A thinking budget on the server, if it has one, caps it.
- **Text only** (`capabilities.input`): opencode tells the model it cannot
  read an image instead of sending one.
- **Timeouts**: `headerTimeout` 1800000 ms (default 300000) for a cold long
  prompt; between stream chunks opencode waits 900000 ms by default.

#### Context size

`context` in `config.nix` is an assumption: 65536 tokens; the server's
context must be at least that. opencode (2.3, read from its bundled code,
not tried) compacts a session at `context` minus the larger of 15% and 16000
tokens, and asks for at most the room left, so a prompt at that size still
gets a reply of about 15000 tokens.

`checks.opencode` keeps what one session starts with within a fifth of
`context`, counting bytes / 3 as tokens (conservative): `AGENTS.md` plus the
larger of the lead's skills (factory and grill-me together) and the largest
agent. Every agent is a subagent, a session of its own (the check fails
otherwise), so an agent and the factory never share one. That leaves the rest
for opencode's own prompt and tools and the work.

### opencode on any system: the portable setup

opencode's config, rules, agents and skills are committed as plain files in
`portable/opencode/`, next to pi's (`portable/pi/`). A machine without Nix
only needs a copy of that folder. [portable/README.md](../portable/README.md)
says how to install opencode in the version they are checked with
(`portable/VERSIONS`), where the files go and what to set in the
environment. They go to `~/.config/opencode/`, on Windows
`%USERPROFILE%\.config\opencode\`: opencode takes `$XDG_CONFIG_HOME/opencode`,
else `.config/opencode` in the home directory, on every system.

`nix run .#portable` writes the folder from `config.nix`
(`packages.portable-tree`). `checks.portable` fails while the committed copy
differs. So a change to `config.nix`, to Claude Code's rules, or a nixpkgs
update that changes them needs `nix run .#portable` and the new files in the
same commit.

Do not copy it onto a home-manager machine: there those files are Nix's.
The portable copy (its `opencode.json` indented by jq) is built from the same
values as the home-manager config (`config.nix`), with these differences, all
checked by `checks.opencode` (it runs opencode against the copy, offline, and
fails on a Nix store or home path in it):

- the address is written in (`url`), no `{env:}`;
- `AGENTS.md` holds the personal rules and the opencode note, not this
  machine's or the jail's lines (they describe NixOS here);
- no MCP server (Playwright here is a Nix store path). To add one (not
  tried), give `opencode.json`:
  ```json
  {
    "mcp": {
      "servers": {
        "playwright": {
          "type": "local",
          "command": ["npx", "-y", "@playwright/mcp@<version>"]
        }
      }
    }
  }
  ```
- the deny rules for files in the home directory (path denies outside a
  project: `~/.ssh`, `~/.gnupg`, ...) keep only their relative forms
  (`.ssh/*`, `*../.ssh/*`). opencode 2.3 does not expand `~` in a policy (the
  check saw such a read from a project outside HOME only asked), so outside
  HOME those reads ask (`external_directory`) instead of being blocked;
- no wrapper: set `OPENCODE_DISABLE_MODELS_FETCH=1`,
  `OPENCODE_DISABLE_CLAUDE_CODE=1` and `OPENCODE_DISABLE_FREE_MODELS=1` in
  the user's environment (Windows: `setx NAME 1`) to get the same switches
  ([Config](#config));
- no git identity: the agents commit as the user's own git config says (here
  they commit as the agent, unsigned).

The provider deny (every provider but `qwen`), the reserved shell denies
(`git push`, `sudo`, `nixos-rebuild`, ...) and the integration and web
search denies are the same in both; `checks.opencode` asserts them.

### Permissions

Like Claude Code here: everything is allowed except what is denied or asks.

- **Denied, hard** (`policies`, `tool.use`):
  - every Claude Code `Bash(...)` deny of `claude-code/settings.json`, as a
    shell rule;
  - its `Read(...)` and `Edit(...)` denies, as path rules (secrets, keys,
    `/etc`, `~/.ssh`, ...);
  - what the personal rules reserve for a human: `git push`,
    `nixos-rebuild`, `nh`, `sops`, `sops-sync`, `sops-register-host`,
    `nix flake update`, `sudo`, `make-installer-stick`, `provision-server`;
  - `opencode service set|unset` (they can change the service's
    environment, address and remote access) and `opencode upgrade`.

  A project config, an agent or "allow always" cannot lift a policy (they
  can lift a permission). A denied call fails with "Blocked by configuration
  policy".

- **Ask** (`permissions`): any path outside the project
  (`external_directory`), `webfetch`, reading `.env` / `.env.*` (not
  `.env.example`).
- **Off**: web search (`websearch: false`; its providers are online
  services), every provider but `qwen`, connecting accounts (`/connect`),
  sharing sessions (`share: disabled`), updates (`update: disable`).

Gaps:

- Shell denies match the command text, so another spelling of the same
  command is not denied (`git -C x push`, `env git push`,
  `sh -c 'git push'`). A shell command can read any file the path denies
  cover (as for Claude Code, [claude-code.md](claude-code.md)). Likewise
  `opencode serve --hostname 0.0.0.0` (a second server on the network) is
  not denied, and neither is `opencode update`, which opencode 2.4.4's
  `--help` lists as another name of `opencode upgrade`.
- Path denies: opencode names a file inside the session's directory or its
  git worktree by its path relative to that directory. So each absolute
  path rule also gets relative forms:
  - the whole path from `/`, for paths of three or more components
    (`home/flodet/.ssh/*`, `run/secrets/*`);
  - each suffix that starts at a dot component (`.ssh/*`, `.config/gh/*`,
    `.netrc`);
  - each of these also after `../` (`*../.ssh/*`);
  - for a session in `~/.config`: `opencode/opencode.json*` and
    `opencode/service.json`.

  Plain folder names never get one: `agents/`, `skills/`, `secrets/`, `etc/`
  stay usable in a project (the check proves it). What a project still
  cannot touch through the file tools: its own dot folders and dotfiles of
  these names (`.ssh/`, `.gnupg/`, `.aws/`, `.config/gh/`,
  `.claude/agents/`, `.netrc`, ...) and the whole-path forms
  (`run/secrets/`, `etc/ssh/ssh_host_*_key`, ...). Not covered: a session
  started in `/` (for `/etc/*` and other two-part paths), in `/home`, or
  inside a denied directory below its dot component (`~/.config/gh`,
  `~/.ssh` itself).

opencode 2 runs no language servers (its LSP config is kept but unused), and
formatters are off by default: a project's checks and its dev shell's tools
do that job, as for Neovim. MCP: Playwright from nixpkgs, as for Claude Code
(`mcp.servers.playwright`).

#### Per project

A project's own `opencode.json` (or `.opencode/`) adds what it needs on top
of the global config, and the global policies still win
([ADR 0010](adr/0010-language-tooling-in-projects.md)). Checked in the source
of opencode 2.3.0:

- **Language servers:** a project cannot add one yet. The `lsp` key is
  parsed (`packages/core/src/config/normalize.ts`, schema
  `packages/schema/src/config/lsp.ts`: `command`, `extensions`, `env`,
  `initialization`), but nothing runs it: the edit and write tools still
  carry "TODO: Notify LSP and collect diagnostics after LSP runtime exists"
  (`packages/core/src/file-mutation.ts`, `tool/plugin/edit.ts`). Once a
  release runs them, the same `lsp` entry in the project's file is the
  place; the binary comes from the dev shell's `PATH`.
- **Formatters:** work per project. Config files apply from the lowest
  priority (global) to the highest (the project's), and a project's
  `formatter` object merges over the earlier ones
  (`packages/core/src/config/plugin/formatter.ts`, `resolve`). A formatter
  runs after opencode writes a file with a matching extension, with `$FILE`
  replaced by its path, in the session's directory, with `environment`
  added (`packages/core/src/formatter.ts`).

  Any `formatter` object (or `true`) also turns on opencode's built-in
  formatters (`packages/core/src/formatter/builtins.ts`): each one whose tool
  it finds on `PATH` (`nixfmt`, `shfmt`, ...), and `prettier`, `oxfmt`,
  `biome` when the project's `package.json` lists them or it has a
  `biome.json`; opencode then installs those from npm. For a file, the first
  of them in the built-in order that exits 0 wins, and the project's own
  entries come after them. So to have only treefmt (the same bytes as
  `nix fmt`, from the dev shell), disable the built-ins for its extensions
  by name:

  ```json
  {
    "formatter": {
      "nixfmt": { "disabled": true },
      "prettier": { "disabled": true },
      "biome": { "disabled": true },
      "treefmt": {
        "command": ["treefmt", "$FILE"],
        "extensions": [".nix", ".md", ".toml"]
      }
    }
  }
  ```

### What still leaves the machine

By itself, nothing but the prompts and files a session sends to the Qwen
server, wherever its address points. The flake check proves it for
`opencode models` and `opencode run` (the TUI is not covered), with the
home-manager config and the portable copy.

What can, only when used:

- `webfetch` (asks);
- the shell tool (the model's commands);
- Playwright's browser;
- plugins or providers a project config adds as npm packages (fetched from
  npm when such a project is opened);
- the built-in `prettier`, `oxfmt` and `biome` formatters, once a project
  config turns formatters on (fetched from npm when its `package.json` or
  `biome.json` asks for them);
- `opencode upgrade` by hand.

A project's `opencode.json` can point `providers.qwen.settings.baseURL`
somewhere else (policies allow or deny a provider by its id, not its
address), and so can `QWEN_BASE_URL` in the environment. So a session in an
untrusted repository can send its prompts and files to the address that
repository names: look at a foreign project's `opencode.json` and
`.opencode/` first. `OPENCODE_DISABLE_PROJECT_CONFIG=1` in the wrapper would
close that hole at the price of every project config (an option, not done).

### In a jail

In a repository jail ([jail.md](jail.md)) `opencode` runs as outside, from
the jail's shell, with these differences:

- **Config read-only**: the host's `~/.config/opencode` entries
  (`opencode.json`, `AGENTS.md`, `agents/`, `skills/`) are bound read-only,
  as `~/.claude` is: neither opencode nor a shell inside can write, remove
  or replace them. The directory around them is the jail home's, so a file
  written next to them (an `opencode.jsonc`) stays in that jail; it cannot
  lift a policy, as on the host. The agent inside can still sidestep the
  whole config (`OPENCODE_CONFIG_DIR`, `XDG_CONFIG_HOME`, `--standalone`):
  that stays within the jail, its home and its network namespace. The
  policies were never the jail's boundary.
- **State per jail**: sessions database, logs and snapshots
  (`~/.local/share/opencode`), `~/.local/state/opencode` and
  `~/.cache/opencode` are the jail's own. Another jail never sees its
  sessions, not even one of the same project (opencode's project is the
  repository's root commit, so a clone is the same project), and the host's
  are not visible inside.
- **No background service**: `~/.config/opencode/service.json` inside is a
  read-only `{"disabled": true}` (from `pkgs/jail`). So every command starts
  a private server for itself on a free loopback port (as `--standalone`
  does) that ends with it, and a TUI's background shells end with the TUI
  (from the source: the private server ends when its client's pipe closes;
  not tried). The host's service settings and its password stay outside.
  `opencode service start` fails inside (it cannot store its password) and
  leaves no registration.

  Why: the shared jail and its one-off commands share the jail home but not
  their network and PID namespaces. Their services would share one
  registration (`~/.local/state/opencode/service.json`) while each listens
  in its own namespace. opencode 2.3 stops a service whose registration
  another one replaced (`cli/src/services/service-registration.ts`, checked
  every 5 s), so they would stop each other, and `opencode service stop`
  would signal a PID of another namespace.

- **Network**: the jail's own namespace
  ([jail.md](jail.md#network-and-d-bus)). The host's service on
  `127.0.0.1:49374` is out of reach, and a server in the jail on that port
  is not reachable from the host (the VM test runs both at once). The model
  server is ordinary outbound traffic, which every jail has (there is no
  egress allowlist). But the jail clears the environment, so
  `QWEN_BASE_URL` is the wrapper's default, `127.0.0.1:8080`, which inside
  is the jail's own loopback: a server on the host's `127.0.0.1` is
  unreachable from every jail (`.jail`'s `port` forwards only from the host
  into the jail). In a jail, use a server on another address (of the host
  or another machine) and set it in the project's `opencode.json`
  (`providers.qwen.settings.baseURL`).
- **Rules**: `AGENTS.md` carries Claude Code's lines for jails
  (`claude-code/jail.md`): when a port or a path outside the repository is
  unreachable and `$JAIL` is set, edit `.jail` and tell the user.

The jail VM test (`checks.jail`) starts opencode there against a fake Qwen
started inside the same jail on `127.0.0.1:8080`, with the generated config
unchanged (`{env:QWEN_BASE_URL}`, the wrapper's default). It checks:

- the reply arrives, and the request goes to `127.0.0.1:8080` for
  `qwen4-35b-a3b` with the personal rules and the jail lines;
- writing, removing and renaming the config files fail;
- a command that starts the service on the host (`session list`) leaves no
  registration, and `opencode service start` fails;
- a `git push` tool call is blocked by policy;
- a second one-off of the same jail lists its sessions, while the jail of a
  clone and the host list none;
- the host's service (running on its port meanwhile) is unreachable inside
  and keeps its PID; once it stops, the host does not reach a server the
  jail runs on the same port.

### Check

```sh
nix build -L .#checks.x86_64-linux.opencode
```

`checks.opencode` runs in the flake's offline sandbox (a few minutes; part
of `nix run .#gate`, not of `nix run .#check`, which does not build it). It
runs the desktop's installed `opencode` twice:

- with its home-manager config as linked, the address coming from
  `QWEN_BASE_URL` set to a fake OpenAI-compatible server on a free port
  (`fake-openai.py`, also the HTTP(S) proxy for every other host);
- with the portable copy (`packages.portable-tree`, what `portable/` must
  equal), the fake on its written-in address `127.0.0.1:8080`.

A positive control runs opencode without the wrapper first and asserts that
the proxy saw its models.opencode.ai fetch, so "no other host" below means
opencode does go through the proxy. Then it asserts:

- **Config**: the address (`{env:QWEN_BASE_URL}` with the wrapper's default
  `127.0.0.1:8080/v1`, or that address written in) and model
  `qwen/qwen4-35b-a3b` (also for session titles); the one provider and its
  two provider policies; the model text-only, with its reasoning field and
  header timeout; both configs keep the provider, integration, web search
  and reserved shell denies; the config validates against the schema
  opencode ships (`share/config.json`).
- **Portable copy**: plain files, no `/nix/store` or home path, no `~/`
  path rule (opencode does not expand it).
- **Requests**: no key and no `Authorization` on any request; every agent
  request carries tools, `max_tokens` (within `output`, not
  `max_completion_tokens`) and the thinking switches
  (`chat_template_kwargs`); the fake's streamed `reasoning_content` comes
  back on the assistant's turn; its tool calls, split over chunks as
  llama-server does, run; `opencode models` lists only
  `qwen/qwen4-35b-a3b`; every request of `opencode run` is a
  `POST /v1/chat/completions` to the fake for the model (no other host, no
  models.opencode.ai); the system prompt carries the personal rules and
  nothing from a decoy `~/.claude`.
- **Agents and skills**: `opencode debug agents` lists `implementer`,
  `reviewer` and `ux-reviewer` as subagents on that model with their steps
  and `edit` rule. The generated files hold no Claude Code tool name, no
  Claude-only name (Codex, superpowers, impeccable, the `run` skill, ...)
  and no programming language or language tool (a word list, whole words,
  any case; Nix is the machine and allowed). The one exemption is
  ux-reviewer's `js` snippets, which run in the browser through Playwright's
  `browser_evaluate`; the UI toolkits its Drivers name (GTK, Qt, Electron
  and others) are what `ux-drive` supports, so they are driver facts and not
  on the list. Each procedure is in the texts it belongs to and in no other.
  What one session starts with stays within a fifth of the configured
  context (`AGENTS.md` with the factory and grill-me skills, or with the
  largest agent; every agent a subagent). The factory and grill-me skills
  are offered to the model (grill-me's procedure only in its own text).
- **Subagents**: a scripted parent's `subagent` calls reach the reviewer
  (offered no editing tool, its write fails, its `.env` read is rejected as
  an ask in `run`) and the implementer (its write succeeds).
- **Denies**: `git push` and `opencode service set` tool calls come back
  blocked. Reading a decoy `~/.ssh` key and writing `opencode.jsonc` into
  the config directory are blocked from a session in HOME and in
  `~/.config` (HOME a git repository).
- **Runtime**: the Playwright MCP server connects (home-manager config
  only); opencode wrote nothing into its config directory but
  `service.json`; neither the CLI's nor the service's log shows a config
  warning.

A failed assertion prints `FAIL:` and what failed. For example
`FAIL: <n> tokens exceed 20% of the 65536-token context` means the generated
`AGENTS.md` with the factory and grill-me skills, or with the largest agent,
grew too big: shorten the Claude Code texts they come from.
