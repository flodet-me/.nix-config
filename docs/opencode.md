# opencode with Qwen

[opencode](https://opencode.ai) (nixpkgs `opencode`, 2.3 in the locked
nixpkgs) is a second coding agent next to Claude Code: it works on its own,
on one model, Qwen3.8-27B behind an OpenAI-compatible API, meant to run on
our own server. Until that exists, it uses the same model hosted by Hetzner's
free experiment ([Hosted Qwen](#hosted-qwen-for-now)). Why this agent and this
setup: [ADR 0009](adr/0009-opencode-second-harness.md).

Module: `home/flodet/_shared/components/opencode` (workstations, imported
next to claude-code in `home/flodet/_shared/desktop.nix`).

## Using it

```sh
opencode                  # TUI in the current directory
opencode run "<prompt>"   # one prompt, answer on stdout
opencode models           # lists hetzner-experiment/Qwen3.8-27B and qwen/Qwen/Qwen3.8-27B, nothing else
```

opencode 2 starts a background service (`opencode service status|stop`) that
can outlive the command that started it (seen after `opencode models`
followed by `opencode run`; the TUI was not tried) and keeps the environment
and binary it was started with: after a switch that changed opencode, run
`opencode service restart`. It listens on 127.0.0.1 at a fixed port (49374),
with a password; its registration (address, pid) is
`~/.local/state/opencode/service.json`, its settings and that password are
`~/.config/opencode/service.json` (mode 0600). A second HOME on the same
machine cannot start its own while one runs (use `--standalone`). A running
service is reused as it is: one started by an opencode without the wrapper
(`nix run nixpkgs#opencode`, say) keeps running without its switches until
`opencode service restart`. `opencode service set|unset` (which can change
the service's environment, address and remote access) and `opencode upgrade`
are denied to the agent. In a repository jail there is no background
service ([In a jail](#in-a-jail)).

## Config

Nix writes the global config; every file is a read-only link into the store:

| File                                          | From                                                                                                                                              |
| --------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `~/.config/opencode/opencode.json`            | `settings` in `default.nix` (provider, model, policies, permissions, MCP)                                                                         |
| `~/.config/opencode/AGENTS.md`                | the personal rules, the machine and the jail lines, `claude-code/{personal,machine,jail}.md` (the files Claude Code reads), plus an opencode note |
| `~/.config/opencode/agents/*.md`              | `implementer`, `reviewer`, `ux-reviewer` from `claude-code/agents/` ([Agents and skills](#agents-and-skills))                                     |
| `~/.config/opencode/skills/factory/SKILL.md`  | `claude-code/skills/factory/SKILL.md`                                                                                                             |
| `~/.config/opencode/skills/grill-me/SKILL.md` | `claude-code/skills/grill-me/SKILL.md` (the factory's planning stage)                                                                             |

opencode never writes these files in normal use (the only thing it writes into
its config is a changed default shell, which then fails). The directory itself
stays writable (for `service.json`); agents and skills for opencode (`agents/`,
`skills/`) are linked into it the same way. opencode also loads an
`opencode.jsonc` there, which could change settings, so the agent may not edit
anything in that directory (as Claude Code's own config is denied to Claude).
Its state (sessions database, logs, snapshots) is in
`~/.local/share/opencode`.

Besides the global config opencode always reads `~/.agents` and, from the
session's directory up, each project's `opencode.json`, `AGENTS.md`,
`.agents` and `.opencode` (agents, skills, commands, plugins); only `.claude`
is switched off. A project config can change settings, including the Qwen
provider's address (see below), but not lift a global policy: per the loader
(`core/src/config.ts`, `config/plugin/policy.ts`), the earliest-loaded file
that has a matching policy decides, and the global one is loaded before every
project file.

Some switches only exist as environment variables; the installed `opencode`
is a wrapper (`wrapper.nix`) that sets them:

| Variable                                     | Effect                                                                                                                                                                                                                              |
| -------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `OPENCODE_DISABLE_MODELS_FETCH=1`            | no model catalog refresh from models.opencode.ai (the catalog bundled in the binary stays)                                                                                                                                          |
| `OPENCODE_DISABLE_CLAUDE_CODE=1`             | no skills from `~/.claude` or a project's `.claude`                                                                                                                                                                                 |
| `OPENCODE_DISABLE_FREE_MODELS=1`             | no hosted free models                                                                                                                                                                                                               |
| `OPENCODE_DISABLE_AUTOUPDATE=true`           | set by nixpkgs' own wrapper: no update check                                                                                                                                                                                        |
| `GIT_*` of `claude-code/settings.json` `env` | every opencode session (TUI, `!` commands, `run`, the background service) commits as the agent, unsigned (`Merge Goblin`, `commit.gpgsign=false`), as Claude Code does; a running service takes it after `opencode service restart` |

## Agents and skills

The factory works under opencode as under Claude Code, from the same facts:
`from-claude.nix` generates opencode's files from Claude Code's
(`home/flodet/_shared/components/claude-code`), rendered for a 27B model:
what exists only in Claude Code is removed, and numbered procedures are
added ([ADR 0011](adr/0011-opencode-qwen-rendering.md)). To change an agent,
the factory skill or the rules, edit the Claude Code file; the next switch
regenerates both (opencode: `opencode service restart`). Preview without a
switch:
`nix eval --raw .#nixosConfigurations.desktop.config.home-manager.users.flodet.xdg.configFile.'"opencode/agents/reviewer.md"'.text`.

- **Agents** (`agents/<name>.md`, opencode 2.3's V2 Markdown format): the
  frontmatter is rebuilt, the body rendered. `description` as is; `mode:
subagent`; `model: inherit` becomes `qwen/Qwen/Qwen3.8-27B`; `maxTurns`
  becomes `steps`; `disallowedTools` becomes `permissions` (`Edit`, `Write`,
  `NotebookEdit` → `edit` denied; so `reviewer` and `ux-reviewer` are
  read-only: opencode does not even offer them `edit`, `write` or `patch`);
  an agent without denies gets `edit` allowed (`implementer`); Claude
  Code-only tools (`Artifact`, `ArtifactComments`, `ArtifactData`) are
  skipped: opencode has no such action. `skills`
  (the own `test-first` and `verify`) is replaced by the procedures below. A
  frontmatter key or tool name without a mapping, or another model, fails
  the evaluation. Shell is not limited for the reviewers, as in Claude Code
  (their text says what they may run); a shell `ask` would be rejected in
  `opencode run` anyway.
- **Skills**: `skills/factory/SKILL.md` and `skills/grill-me/SKILL.md`,
  frontmatter as is (`name`, `description`; grill-me's
  `disable-model-invocation` is dropped: opencode's factory loads it with the
  `skill` tool, where Claude Code's reads it by path), body rendered.
  `consult-codex` is Claude Code's only (Codex is authorized for Claude), so
  opencode has no copy.
- **Rules**: `AGENTS.md` is `personal.md`, `machine.md` and `jail.md`,
  rendered, plus the note ("In opencode": Bash is `shell`, spawning an agent
  is the `subagent` tool, skills load with the `skill` tool, Playwright MCP
  tools go through `execute`, a project's `CLAUDE.md` and `.claude` agents
  and skills are read by hand, asks in `opencode run` are rejected). The
  note is only here: every session and subagent gets `AGENTS.md`.
- **Rendering** (every generated text): the body is read as Markdown blocks,
  each bullet, numbered item or paragraph with its wrapped lines joined into
  one line (blank lines, headings, table rows, quotes, fenced and indented
  code stay as they are), so a key does not depend on how the source wraps.
  Then:
  - `blocks` drops a block that contains a key (Codex consultation, the
    brain and its drafts, the superpowers paragraph of the factory,
    impeccable's audit step) or replaces it; a block that two keys hit
    fails the evaluation;
  - `mapping` rewrites names and phrases: `run_in_background` → the shell
    tool's `background: true`; `SendMessage` → the `subagent` tool with the
    agent's `sessionID`; "die at 10 minutes" → their timeout (2 minutes);
    `.claude/agents/` → `.claude/agents/` or `.opencode/agents/` (skills
    likewise: opencode loads a project's `.opencode` ones, the note says to
    read the `.claude` ones by hand); the Codex, brain ("relevant lessons"),
    superpowers, impeccable and `run` skill phrases inside kept bullets; the
    factory's parallel items;
  - HTML comments (notes for maintainers) are dropped, and no line ends in
    a space.

  A key of `blocks` or `mapping` that its sources no longer contain fails
  the evaluation: a changed Claude Code file is noticed, and its rule is
  updated in the same change.

- **Procedures** (`opencode/qwen/*.md`), appended in place of the
  `test-first`, `debugging` and `verify` skills Claude Code's agents use: numbered steps, one
  action each, with stop conditions and an exact report format. `test-first`
  (write the failing test, see it fail for the right reason, smallest code,
  rerun, clean up), `debugging` (reproduce, the first error, one hypothesis,
  smallest experiment, stop after 2 failed fixes) and `verify` (run it now,
  quote the last lines, `not checked:` for the rest). The implementer gets
  all three, the reviewer `verify`, the factory skill `verify` and
  `factory`, grill-me `grill` (the question format, rounds until no question
  is left, confirm, then `Decisions:` in the goal's entry; in `opencode run`,
  where a question is rejected, it takes the recommended answers as
  Assumptions and reports the stage skipped).
- **Factory, linear**: one item and one subagent at a time (the parallel
  sentence is removed, ux-reviewer runs after the reviewer), and
  `qwen/factory.md` walks sections 1 to 7 as a numbered checklist (resume
  and status included) with the stop-and-report points: a failed round is
  counted before the item goes back to its implementer, an aborted rebase
  sends it back without a merge. Its step 6 is the planning stage: run
  grill-me when the user asks, otherwise offer it in one line and go on; in
  `opencode run` skip it and say so. It refers to the skill's sections and
  quotes their headings and commands; a heading, command or restated limit
  the skill no longer contains fails the evaluation (`qwen/grill.md` likewise
  against grill-me).

How opencode 2.3 runs them (from its source, `packages/core/src/tool/plugin/`):

- `subagent` (`agent`, `description`, `prompt`, optional `sessionID`) starts
  a child session with fresh context; it **always runs in the background**:
  the call returns at once, the parent gets a `<subagent>` message each time
  the child goes idle, and a call with the child's `sessionID` sends it a
  follow-up (the factory's "back to the same implementer"). A child gets the
  global `AGENTS.md` and the skills too. Depth is limited to 1
  (`experimental.subagent_depth`): an implementer cannot spawn agents of its
  own. `opencode run` waits for its subagents before it exits.
- `shell` has `background: true` (no timeout, a notice when it ends); a
  foreground command has a 2-minute timeout. Checks and Gates run in the
  background, as under Claude Code.
- **ask in `opencode run`**: nobody can answer, so every ask of the run's
  session and its subagents is rejected with the feedback "This
  non-interactive run cannot ask the user for permission ... Continue without
  this action", and questions are cancelled (`cli/src/run/noninteractive.ts`);
  `opencode run --auto` instead approves each ask once. Denies and policies
  hold either way. Here that rejects, in a run, any path outside the project
  (`external_directory`), `webfetch` and `.env` reads; a factory run that
  needs them runs in the TUI, or `--auto` where approving every ask is
  acceptable.

What differs from Claude Code: no Codex consultation; no superpowers
(the procedures instead), claude-obsidian (brain queries and drafts),
impeccable or `run` skill; the factory builds one item at a time; no `isolation`
option (the factory makes its worktrees itself anyway); asks in `opencode
run` are rejected; one model for everything; a project's `.claude` agents and
skills (an agent override, a skill the `## Factory` Skills line names) are not
loaded (`OPENCODE_DISABLE_CLAUDE_CODE`): the note tells the agent to read such
a file and follow it, and to pass an override's text to the subagent.

## Hosted Qwen (for now)

Two providers, both allowed by the policies (every other provider is
denied, free models stay off): `qwen`, the self-hosted server below, and
`hetzner-experiment`, [Hetzner's Inference API
experiment](https://docs.hetzner.com/general/company-and-policy/experiments/inference/)
at `https://inference.hetzner.com/v1` with the model `Qwen3.8-27B` (the same
model; dense, 262144 tokens of context, text and images; configured with the
same `context` and `output` as the server). Not the id `hetzner`: opencode's
bundled catalog has a provider of that id (stored compressed, so a text
search of the binary misses it), and the config merges with it: with the id
`hetzner`, `opencode models` also listed `hetzner/Qwen/Qwen3.6-35B-A3B-FP8`
(reproduced offline: catalog fetch off, a dead proxy, an empty HOME).

**The switch** is one line in `default.nix`, the default of
`opencode.provider`; back to the self-hosted server is `"qwen"` there:

```nix
default = "hetzner-experiment";
```

It chooses the provider of the default model, the session titles and the
generated agents. Switch, then `opencode service restart`.

**The token** never goes into the repository or the Nix store: opencode reads
it from `HETZNER_API_KEY` (the provider's `env`) and sends it as
`Authorization: Bearer`. Where to create it is **unverified**: Hetzner's
two pages conflict. The experiment page (above) names the Experiments
console (<https://experiments.hetzner.com>); Hetzner's newer Inference API
docs (changed 2026-11-11) create tokens in the Hetzner Console, Project,
Inference, give other limits (100 requests a minute per model and token, a
default monthly spending cap of 10 EUR) and list no Qwen 3.8, and models.dev
marks Hetzner's Qwen3.8-27B deprecated. Most likely the Hetzner Console.
Read it into the shell you start opencode from without echo or shell
history, then first ask which models are served (Hetzner calls that list
definitive); if `Qwen3.8-27B` is not in it, switch back to `qwen`:

```sh
read -rs HETZNER_API_KEY && export HETZNER_API_KEY
curl -s -H "Authorization: Bearer $HETZNER_API_KEY" https://inference.hetzner.com/v1/models
opencode
```

Every process started from that shell can read it, Claude Code too.

Without it (empty or unset) opencode itself would just send no key and say
nothing (tried with 2.3); the wrapper stops every `opencode` command first, except `-h`, `--help`,
`-v`, `--version`, `service stop` and `service status`:

```text
opencode: HETZNER_API_KEY is not set: export your token first (docs/opencode.md, Hosted Qwen)
```

The background service has the environment of the command that started it:
one started without the key, or before you changed it, needs
`opencode service restart` from a shell that has it. Its own settings
(`opencode service set`) are the user's, denied to the agent. Storing the
token in sops is a human step and not done.

**What leaves the machine** with it: every prompt, the system prompt (the
personal rules, agents, skills), and every file, command output and web page
the model reads in a session, to Hetzner. Hetzner says it stores no request
or response content. The model's shell inherits `HETZNER_API_KEY`, so a
session can read the token (`echo $HETZNER_API_KEY`) and a command can send
it on.

**Limits** (the experiment page; the newer docs above say otherwise): free
while experimental, and "This Experiment will end on
8 December 2026"; after that, switch back to `qwen`. Per API key and 60
seconds: 10 requests, 4M input tokens, 100k output tokens (HTTP 429 over
them); an agent session makes a request per step, so 10 a minute is the
limit you meet first. **Unverified**: Hetzner documents neither tool calling
nor streaming (opencode needs both); the check runs against a fake server, so
the user's first real session is the test.

## The server (placeholder)

The address is a placeholder until the server exists: `qwenURL` in
`default.nix`, `http://qwen:8000/v1`, the only place it is set. Change that
line (and nothing else) to the server's `http(s)://<host>:<port>/v1`, then
switch and `opencode service restart`. No API key for now; when the server
gets one, add `env = [ "QWEN_API_KEY" ]` to the provider (opencode reads the
key from that variable).

The model is `Qwen/Qwen3.8-27B`; session titles use the same model
(`agents.title`). Its context in the config, `context` in `default.nix`, is
an assumption: 65536 tokens, with replies of up to 16000 (`output`). The
model's real serving context is not sourced (262144 is the maximum in the
published recipe, which is unverified, and a 27B model on one GPU is usually
served with less), so the server's `--max-model-len` must be at least
`context`; set `context` to the server's value once it exists. opencode
(2.3, read from its bundled code, not tried) compacts a session at
`context` minus the larger of 15% and 16000 tokens, so a prompt at that
size plus a full reply fits. `checks.opencode`
keeps `AGENTS.md`, the largest agent and the factory skill together, at
bytes / 3 as tokens (conservative), within a fifth of `context`, which leaves the rest for
opencode's own prompt and tools and the work. grill-me is not added: it loads
with the factory, in a session that holds no agent, and the check keeps it
smaller than the largest agent.

Server recipe (from recipes.vllm.ai, **unverified**: not run here; its
`--max-model-len 262144` lowered to `context`):

```sh
vllm serve Qwen/Qwen3.8-27B --max-model-len 65536 \
  --enable-auto-tool-choice --tool-call-parser qwen3_coder --reasoning-parser qwen3
```

opencode needs tool calls (`--enable-auto-tool-choice` and the parser) and
streams. The desktop's RTX 3070 (8 GB) is far too small for a 27B model
(about 54 GB of weights in bf16, about 14 GB in 4 bit, plus the KV cache
for a long context); it needs a server GPU with enough memory, or a
quantized build with a shorter `--max-model-len`.

## Permissions

Like Claude Code here: everything is allowed except what is denied or asks.

- **Denied, hard** (`policies`, `tool.use`): every Claude Code `Bash(...)`
  deny of `claude-code/settings.json` as a shell rule, its `Read(...)` and
  `Edit(...)` denies as path rules (secrets, keys, `/etc`, `~/.ssh`, ...), and
  what the personal rules reserve for a human: `git push`, `nixos-rebuild`,
  `nh`, `sops`, `sops-sync`, `sops-register-host`, `nix flake update`, `sudo`,
  `make-installer-stick`, `provision-server`. A project config, an agent or
  "allow always" cannot lift a policy (they can lift a permission). A denied
  call fails with "Blocked by configuration policy".
- Shell denies match the command text, so another spelling of the same
  command is not denied (`git -C x push`, `env git push`, `sh -c 'git push'`),
  and a shell command can read any file the path denies cover (as for Claude
  Code, [claude-code.md](claude-code.md)). Likewise `opencode serve
--hostname 0.0.0.0` (a second server on the network) is not denied.
- Path denies: opencode names a file inside the session's directory or its
  git worktree by its path relative to that directory, so each absolute
  path rule also gets relative forms: the whole path from `/` (for paths of
  three or more components: `home/flodet/.ssh/*`, `run/secrets/*`) and each
  suffix that starts at a dot component (`.ssh/*`, `.config/gh/*`,
  `.netrc`), each also after `../` (`*../.ssh/*`); for a session in
  `~/.config`, `opencode/opencode.json*` and `opencode/service.json`. Plain
  folder names never (`agents/`, `skills/`, `secrets/`, `etc/` stay usable in
  a project; the check proves it). What a project still cannot touch through
  the file tools: its own dot folders and dotfiles of these names (`.ssh/`,
  `.gnupg/`, `.aws/`, `.config/gh/`, `.claude/agents/`, `.netrc`, ...) and
  the whole-path forms (`run/secrets/`, `etc/ssh/ssh_host_*_key`, ...).
  Not covered: a session started in `/` (for `/etc/*` and other two-part
  paths), in `/home`, or inside a denied directory below its dot component
  (`~/.config/gh`, `~/.ssh` itself).
- **Ask** (`permissions`): any path outside the project
  (`external_directory`), `webfetch`, reading `.env` / `.env.*` (not
  `.env.example`).
- **Off**: web search (`websearch: false`; its providers are online
  services), every provider but `qwen`, connecting accounts (`/connect`),
  sharing sessions (`share: disabled`), updates (`update: disable`).

opencode 2 runs no language servers (its LSP config is kept but unused) and
formatters are off by default: a project's checks and its dev shell's tools
do that job, as for Neovim.

**Per project** ([ADR 0010](adr/0010-language-tooling-in-projects.md)): a
project's own `opencode.json` (or `.opencode/`) adds what it needs on top of
the global config, and the global policies still win (above). Checked in
the source of opencode 2.3.0:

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
  runs after opencode writes a file with a matching extension, `$FILE`
  replaced by its path, in the session's directory, with `environment`
  added (`packages/core/src/formatter.ts`). Any `formatter` object (or
  `true`) also turns on opencode's built-in formatters
  (`packages/core/src/formatter/builtins.ts`): each one whose tool it finds
  on `PATH` (`nixfmt`, `shfmt`, ...), and `prettier`, `oxfmt`, `biome`
  when the project's `package.json` lists them or has a `biome.json`,
  which opencode then installs from npm. For a file the first of them in
  the built-in order that exits 0 wins, the project's own entries come
  after them, so to have only treefmt (the same bytes as `nix fmt`, from
  the dev shell) disable the built-ins for its extensions by name:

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

MCP: Playwright from nixpkgs, as for Claude Code (`mcp.servers.playwright`).

## What still leaves the machine

With the self-hosted `qwen` active, nothing by itself: the flake check
proves it for `opencode models` and `opencode run` (the TUI is not covered).
With `hetzner-experiment` active (for now), every session sends its prompts
and what the model reads to Hetzner ([Hosted Qwen](#hosted-qwen-for-now)).
What can, only when used: `webfetch` (asks), the shell
tool (the model's commands), Playwright's browser, plugins or providers a
project config adds as npm packages (fetched from npm when such a project is
opened), the built-in `prettier`, `oxfmt` and `biome` formatters once a
project config turns formatters on (fetched from npm when its `package.json`
or `biome.json` asks for them), and `opencode upgrade` by hand. A project's `opencode.json` can
point `providers.qwen.settings.baseURL` (or `hetzner-experiment`'s, which
also gets your `HETZNER_API_KEY`) somewhere else (policies allow or
deny a provider by its id, not its address), so a session in an untrusted
repository can send its prompts, files and the token to the address that repository
names: look at a foreign project's `opencode.json` and `.opencode/` first.
`OPENCODE_DISABLE_PROJECT_CONFIG=1` in the wrapper would close that hole at
the price of every project config (an option, not done).

## In a jail

In a repository jail ([jail.md](jail.md)) `opencode` runs as outside, from
the jail's shell, with these differences:

- **Config read-only**: the host's `~/.config/opencode` entries
  (`opencode.json`, `AGENTS.md`, `agents/`, `skills/`) are bound read-only,
  as `~/.claude` is: neither opencode nor a shell inside can write, remove
  or replace them. The directory around them is the jail home's, so a file
  written next to them (an `opencode.jsonc`) stays in that jail; it cannot
  lift a policy, as on the host. The agent inside can still sidestep the
  whole config (`OPENCODE_CONFIG_DIR`, `XDG_CONFIG_HOME`, `--standalone`):
  that stays within the jail, its home and its network namespace; the
  policies were never the jail's boundary.
- **State per jail**: sessions database, logs and snapshots
  (`~/.local/share/opencode`), `~/.local/state/opencode` and
  `~/.cache/opencode` are the jail's own. Another jail never sees its
  sessions, also not one of the same project (opencode's project is the
  repository's root commit, so a clone is the same project), and the host's
  are not visible inside.
- **No background service**: `~/.config/opencode/service.json` inside is a
  read-only `{"disabled": true}` (from `pkgs/jail`), so every command starts
  a private server for itself on a free loopback port (as `--standalone`
  does) that ends with it, so a TUI's background shells end with the TUI
  (from the source: the private server ends when its client's pipe closes;
  not tried). The
  host's service settings and its password stay outside. Why: the shared
  jail and its one-off commands share the jail home but not their network
  and PID namespaces, so their services would share one registration
  (`~/.local/state/opencode/service.json`) while each listens in its own
  namespace; opencode 2.3 stops a service whose registration another one
  replaced (`cli/src/services/service-registration.ts`, checked every 5 s),
  so they would stop each other, and `opencode service stop` would signal
  a PID of another namespace. `opencode service start` fails inside (it
  cannot store its password) and leaves no registration.
- **Network**: the jail's own namespace ([jail.md](jail.md#network-and-d-bus)):
  the host's service on `127.0.0.1:49374` is out of reach, and a server in
  the jail on that port is not reachable from the host (the VM test runs
  both at once). The model server is ordinary outbound traffic, which every
  jail has (there is no egress allowlist), so nothing needs approving for
  `qwenURL`: its host name must resolve (DNS, or `/etc/hosts`, which the
  jail reads) and it must not be the workstation's own loopback. A model
  served on the host's `127.0.0.1` is unreachable from every jail (`.jail`'s
  `port` forwards only from the host into the jail): serve it on another
  address of the host or on another machine.
- **Rules**: `AGENTS.md` carries Claude Code's lines for jails
  (`claude-code/jail.md`): when a port or a path outside the repository is
  unreachable and `$JAIL` is set, edit `.jail` and tell the user.

With the hosted provider active, opencode in a jail fails with the
missing-key message ([Hosted Qwen](#hosted-qwen-for-now)): the jail starts
with a cleared environment and does not pass `HETZNER_API_KEY` in (not
tried in a jail; read from `jail.sh`). Use it outside a jail for now, or
switch to `qwen`.

The jail VM test (`checks.jail`) sets `opencode.provider = "qwen"` and starts
opencode there against a fake Qwen
on another test machine, named `qwen` in the host's `/etc/hosts`, with the
generated config otherwise unchanged (`http://qwen:8000/v1`): the reply arrives, the
request goes to `qwen:8000` for `Qwen/Qwen3.8-27B` with the personal rules
and the jail lines, writing, removing and renaming the config files fail,
a command that starts the service on the host (`session list`) leaves no
registration and `opencode service start` fails, a `git push` tool call is blocked by
policy, a second one-off of the same jail lists its sessions while the jail
of a clone and the host list none, the host's service (running on its port
meanwhile) is unreachable inside and keeps its PID, and once it stops, the
host does not reach a server the jail runs on the same port.

## Check

`checks.opencode` (flake, offline sandbox, about two minutes): the desktop's
installed `opencode` and its generated config, with only the providers'
addresses swapped for a fake OpenAI-compatible server (`fake-openai.py`, also
the HTTP(S) proxy for every other host), and all of it again for the other
provider choice (the desktop's configuration with `opencode.provider` set to
it). It asserts the active provider's address and model in the config (also
for session titles), the two providers and the two provider policies, that
the hosted one reads `HETZNER_API_KEY`, that with a fake key every request
carries it as `Bearer` when the hosted provider is active and no
`Authorization` when the self-hosted one is, that without the variable the
hosted choice fails naming it and sends nothing while the self-hosted one
runs,
the config against the schema opencode ships (`share/config.json`), that
`opencode models` lists only the two Qwen models (with the key set, so
opencode's own `hetzner` catalog entry would show), that every request of
`opencode run` is a `POST /v1/chat/completions` to the fake for the active
model (no other host, no models.opencode.ai), that the system
prompt carries the personal rules and nothing from a decoy `~/.claude`, that
`opencode debug agents` lists `implementer`, `reviewer` and `ux-reviewer` as
subagents on the active provider's model with their steps and `edit` rule, that the
generated files hold no Claude Code tool name, no Claude-only name (Codex,
superpowers, obsidian, impeccable, brain, the `run` skill, ...) and no
programming language or language tool (a word list, whole words, any case;
Nix is the machine and allowed; the one exemption is ux-reviewer's `js`
snippets, which run in the browser through Playwright's `browser_evaluate`;
the UI toolkits its Drivers name, GTK, Qt, Electron and others, are what
`ux-drive` supports, so they are driver facts and not on the list), that each procedure is in the texts it
belongs to and in no other, that `AGENTS.md`, the largest agent and the
factory skill stay within a fifth of the configured context, that a scripted parent's
`subagent` calls reach the reviewer (offered no editing tool, its write
fails, its `.env` read is rejected as an ask in `run`) and the implementer
(its write succeeds), that the factory and grill-me skills are offered to the model (grill-me
smaller than the largest agent, its procedure only in its own text), that
`git push` and `opencode service set` tool calls come back blocked, that
reading a decoy `~/.ssh` key and writing `opencode.jsonc` into the config
directory are blocked from a session in HOME and in `~/.config` (HOME a git
repository), that the Playwright
MCP server connects, that opencode wrote nothing into its config directory
but `service.json`, and that neither the CLI's nor the service's log shows a
config warning. A positive control runs opencode without the wrapper first
and asserts the proxy saw its models.opencode.ai fetch, so "no other host"
means opencode does go through the proxy.

```sh
nix build -L .#checks.x86_64-linux.opencode
```
