# opencode with a self-hosted Qwen

[opencode](https://opencode.ai) (nixpkgs `opencode`, 2.3 in the locked
nixpkgs) is a second coding agent next to Claude Code: it works on its own,
on one model that runs on our own server, Qwen3.8-27B behind an
OpenAI-compatible API. Why this agent and this setup:
[ADR 0009](adr/0009-opencode-second-harness.md).

Module: `home/flodet/_shared/components/opencode` (workstations, imported
next to claude-code in `home/flodet/_shared/desktop.nix`).

## Using it

```sh
opencode                  # TUI in the current directory
opencode run "<prompt>"   # one prompt, answer on stdout
opencode models           # lists qwen/Qwen/Qwen3.8-27B and nothing else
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
are denied to the agent.

## Config

Nix writes the global config; both files are read-only links into the store:

| File                               | From                                                                                                   |
| ---------------------------------- | ------------------------------------------------------------------------------------------------------ |
| `~/.config/opencode/opencode.json` | `settings` in `default.nix` (provider, model, policies, permissions, MCP)                              |
| `~/.config/opencode/AGENTS.md`     | the personal rules, `claude-code/personal.md` (the same file Claude Code reads), plus an opencode note |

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

| Variable                           | Effect                                                                                     |
| ---------------------------------- | ------------------------------------------------------------------------------------------ |
| `OPENCODE_DISABLE_MODELS_FETCH=1`  | no model catalog refresh from models.opencode.ai (the catalog bundled in the binary stays) |
| `OPENCODE_DISABLE_CLAUDE_CODE=1`   | no skills from `~/.claude` or a project's `.claude`                                        |
| `OPENCODE_DISABLE_FREE_MODELS=1`   | no hosted free models                                                                      |
| `OPENCODE_DISABLE_AUTOUPDATE=true` | set by nixpkgs' own wrapper: no update check                                               |

## The server (placeholder)

The address is a placeholder until the server exists: `qwenURL` in
`default.nix`, `http://qwen:8000/v1`, the only place it is set. Change that
line (and nothing else) to the server's `http(s)://<host>:<port>/v1`, then
switch and `opencode service restart`. No API key for now; when the server
gets one, add `env = [ "QWEN_API_KEY" ]` to the provider (opencode reads the
key from that variable).

The model is `Qwen/Qwen3.8-27B` with a 262144-token context and up to 32768
output tokens; session titles use the same model (`agents.title`).

Server recipe (from recipes.vllm.ai, **unverified**: not run here):

```sh
vllm serve Qwen/Qwen3.8-27B --max-model-len 262144 \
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

MCP: Playwright from nixpkgs, as for Claude Code (`mcp.servers.playwright`).

## What still leaves the machine

Nothing by itself: the flake check proves it for `opencode models` and
`opencode run` (the TUI is not covered). What can, only when used: `webfetch` (asks), the shell
tool (the model's commands), Playwright's browser, plugins or providers a
project config adds as npm packages (fetched from npm when such a project is
opened), and `opencode upgrade` by hand. A project's `opencode.json` can
point `providers.qwen.settings.baseURL` somewhere else (policies allow or
deny a provider by its id, not its address), so a session in an untrusted
repository can send its prompts and files to the address that repository
names: look at a foreign project's `opencode.json` and `.opencode/` first.

## Check

`checks.opencode` (flake, offline sandbox, about a minute): the desktop's
installed `opencode` and its generated config, with only the address swapped
for a fake OpenAI-compatible server (`fake-openai.py`, also the HTTP(S) proxy
for every other host). It asserts the placeholder and model in the config,
the config against the schema opencode ships (`share/config.json`), that
`opencode models` lists only the Qwen model, that every request of
`opencode run` is a `POST /v1/chat/completions` to the configured address for
`Qwen/Qwen3.8-27B` (no other host, no models.opencode.ai), that the system
prompt carries the personal rules and nothing from a decoy `~/.claude`, that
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
