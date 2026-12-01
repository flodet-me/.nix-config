# 0009: opencode as a second, independent agent on a self-hosted model

Date: 2026-11-30. Status: accepted, implemented on `desktop` and `laptop`; its "one shared text" (rules, agents and factory skill shared with Claude Code plus a note) is superseded by [ADR 0011](0011-opencode-qwen-rendering.md)
([opencode.md](../opencode.md)).

## Context

Goal G-19 (docs/goals.md): an agent harness that works in parallel to and
without Claude Code, on a model that runs on our own server (Qwen3.8-27B,
OpenAI-compatible API, no API key yet, address still a placeholder). It must
follow the same personal rules and refuse the same things as Claude Code, it
must not reach anything but that server by itself, and it must survive a
reinstall like the rest of the config (local first, `personal.md`).

## Options

Harness (2 to 5 as recalled, not checked against their current documentation):

1. **opencode** (nixpkgs): a full agent (TUI, `run`, agents, skills, MCP,
   permissions), any OpenAI-compatible provider, a config file with a
   published JSON schema, hard `policies` that deny providers and tool calls
   above project config, a markdown agent and skill format close to Claude
   Code's (what G-19 O2 builds on).
2. **aider**: strong editing loop, but no agents, skills or MCP; permissions
   are confirm-or-not.
3. **goose**: agents and MCP, but no per-command shell rules that a project
   cannot lift.
4. **crush**: close to opencode in shape, smaller ecosystem, no policy layer.
5. **codex CLI with an OSS provider**: already installed (consult-codex), but
   built around OpenAI's models and login; a second config of the same tool
   would not be independent of the Codex setup.

Config ownership:

1. **Read-only store links** for `opencode.json` and `AGENTS.md`.
2. **A writable file with a Nix merge on activation**, as for Claude Code
   ([ADR 0005](0005-nix-owns-claude-config.md)) and Codex.

## Decision

opencode, with read-only links: opencode 2.3 does not write its global
config in normal use (only a changed default shell is written back; the
check asserts nothing else appears there but the service's `service.json`), so the
merge that Claude Code and Codex need buys nothing here. The module
(`home/flodet/_shared/components/opencode`) generates `opencode.json` in Nix:
one provider `qwen` (openai-compatible) at one placeholder address, every
other provider and web search denied by policy, updates, sharing and account
connections off. Switches that exist only as environment variables (models
catalog fetch, `~/.claude` skills, hosted free models) are set by a wrapper
around the nixpkgs package. Hard denies are generated from Claude Code's deny
list (`claude-code/settings.json`) plus the commands the personal rules
reserve for a human, so the two agents cannot drift apart; asks stay
`permissions`. `AGENTS.md` is `claude-code/personal.md` plus a short opencode
note, from the same file. A flake check runs the installed package and config
offline against a fake server.

## Consequences

- One more agent to keep current: opencode moves fast (V1 to V2 changed most
  config keys); a nixpkgs bump can break the config, and the flake check
  (schema, run, policy) is what notices.
- The global config files cannot be changed through opencode's own tools
  (read-only links, the config directory edit-denied, `opencode service
set` denied); a change is a Nix change and a switch, then `opencode service
restart` (its background service keeps the old binary and environment). The
  agent's shell can still write an `opencode.jsonc` or the service's
  settings, and a project config can change settings (not policies): the
  shell is as open as Claude Code's.
- opencode names files inside the session's directory by relative paths, so
  the path denies also get the relative forms that start at a dot component
  or at `/`; a project's own dot folders of those names (`.ssh/`,
  `.config/gh/`, ...) are denied too, plain folders (`agents/`, `secrets/`)
  are not, and a session started inside a denied directory is not covered
  (opencode.md, Permissions).
- The personal rules name Claude Code skills and commands; opencode gets a
  note on how they read there. The factory skill and the implementer,
  reviewer and ux-reviewer agents are generated from Claude Code's files
  (`opencode/from-claude.nix`, [opencode.md](../opencode.md#agents-and-skills)).
- opencode's bundled model catalog (models.dev snapshot) stays at the
  packaged version, since refreshing it would phone home.
- Hard denies follow Claude Code's list automatically; a rule added there
  reaches opencode at the next switch, a rule removed there too.
- In a repository jail (G-19 O3) opencode gets the host's config read-only
  (bound like `~/.claude`), its own state, Claude Code's jail lines in
  `AGENTS.md`, and no background service: the jail binds a read-only
  `service.json` with `disabled: true`, because the shared jail and its
  one-offs share the registration but not network and PID namespaces, and
  opencode stops a service whose registration another replaced. A command
  in a jail runs its own private server; a TUI's background shells end with
  it ([opencode.md](../opencode.md#in-a-jail)).
- The server itself, its GPU and an API key are outside this decision.
- Until the server exists (G-23, 2026-12-01), the same model comes from
  Hetzner's free hosted experiment (ends 2026-12-08), a second allowed
  provider chosen by one line (`opencode.provider`): prompts and the files
  the model reads leave the machine to Hetzner while it is active, and its
  token comes from the user's shell (`HETZNER_API_KEY`). Switching back is
  that line ([opencode.md](../opencode.md#hosted-qwen-for-now)).

## Evidence

- `home/flodet/_shared/components/opencode/{default.nix,wrapper.nix,test.sh,fake-openai.py}`,
  `flake.nix` (`checks.opencode`), [opencode.md](../opencode.md).
- opencode 2.3.0 source (nixpkgs `opencode.src`): `cli/src/server-process.ts`
  (environment switches), `core/src/models-dev.ts` (catalog fetch from
  models.opencode.ai), `core/src/config/discovery.ts` (`~/.claude` only for
  skills), docs `policies.mdx`, `permissions.mdx`, `migrate-v1.mdx` (no
  language servers in V2).

Decided by: agent
