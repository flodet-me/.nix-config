# pi with Qwen

[pi](https://pi.dev) (nixpkgs `pi-coding-agent`, 1.6.0 in the locked
nixpkgs) is a third coding agent next to Claude Code and opencode, on the
same model: Qwen4-35B-A3B from an OpenAI-compatible server this repository
does not run ([opencode.md, The Qwen server](opencode.md#the-qwen-server)
says what that server must do). Untested against a real server;
`checks.pi` proves pi's side against a fake one. Why: [ADR 0014](adr/0014-opencode-qwen4.md).

Module: `home/flodet/_shared/components/pi` (workstations, imported next to
opencode in `home/flodet/_shared/desktop.nix`); the server's facts are
`home/flodet/_shared/components/qwen-server.nix`, shared with opencode.

## Using it

`pi` in a project starts a session on `qwen/qwen4-35b-a3b` at thinking
level `low`; `pi -p "..."` answers once and exits. `Shift+Tab` changes the
thinking level, `/model` the model, both for the session only (below).
Projects' `AGENTS.md` and `CLAUDE.md` load as context; pi gets no global
rules, agents or skills from Claude Code's files (opencode's rendering is
written for opencode's tools).

## Config

Nix owns two read-only links in `~/.pi/agent`, from `config.nix` (sessions, `auth.json` and
the rest of the directory stay pi's):

| File            | What                                                                                                                       |
| --------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `models.json`   | the one provider `qwen`: `http://127.0.0.1:8080/v1`, `openai-completions`, the model with its context, output and sampling |
| `settings.json` | `defaultProvider` `qwen`, `defaultModel`, `defaultThinkingLevel` `low`, `enabledModels` `qwen/*`                           |

pi reads both in place; a change made in the TUI is not saved (the file is
read-only) and lasts for the session. A project's `.pi/settings.json` still
applies after pi asks to trust the project.

The address is written in: pi 1.6 does not read an environment variable in
`baseUrl` (tried: `"$QWEN_BASE_URL"` gives "Invalid URL"), so unlike
opencode's `QWEN_BASE_URL` another address is a change to `url` in
`qwen-server.nix`.

The wrapper sets `PI_OFFLINE=1` (no model catalog refresh or other network
traffic at startup; pi 1.7 has no telemetry left to switch off) and the agents' git identity from Claude Code's `settings.json`
(`GIT_*`: it commits as the agent, unsigned).

## What it sends

The same request as opencode (asserted by `checks.pi`):

- `model` `qwen4-35b-a3b`, `max_tokens` 32768 (not `max_completion_tokens`),
  the model card's sampling (`temperature` 1.0, `top_p` 0.95, `top_k` 20,
  `min_p` 0), streamed, with pi's tools (`read`, `bash`, `edit`, `write`).
- Thinking through the chat template (`thinkingFormat: "chat-template"`):
  `chat_template_kwargs: {"enable_thinking": true, "reasoning_effort":
"low", "preserve_thinking": false}`; no top-level `reasoning_effort`.
- Each thinking level maps to an effort Qwen4's template takes (it raises
  an error on any other, such as `medium`): `off` sends `enable_thinking:
false` with `reasoning_effort: "off"`; `minimal` and `low` send `low`;
  `medium` and `high` send `high`; `xhigh` and `max` send `xhigh` (the
  levels mapped to `null` in `models.json`, which pi clamps to a neighbour).
- The thinking streamed as `reasoning_content` comes back on the
  assistant's turn; with `preserve_thinking: false` the template drops it
  from turns before the last user message.

## Safety

pi has no permission system: it runs every command, edit and write the
model decides on, with the user's rights (pi's own `docs/security.md`).
Claude Code's and opencode's deny lists (`git push`, `sudo`,
`nixos-rebuild`, `~/.ssh`, ...) have no counterpart here. Run it in a
repository jail ([jail.md](jail.md)) for anything but a trusted task.

## pi on any system

`portable/pi/` holds the same `models.json` and `settings.json` as plain
files (indented by jq; written by `nix run .#portable` from
`components/pi/config.nix`, compared by `checks.portable`), to copy into
`~/.pi/agent/` (Windows: `%USERPROFILE%\.pi\agent\`) on a machine without
Nix. [portable/README.md](../portable/README.md) says how to install pi in
the version they are checked with (`portable/VERSIONS`). What the copy
lacks is the wrapper: set `PI_OFFLINE=1` in the environment; without the `GIT_*` identity pi commits as the user's own git
config says.

## In a jail

The jail home gets `models.json` and `settings.json` from the home-manager
generation like every home-manager file; sessions stay in the jail home.
The address `127.0.0.1:8080` is the jail's own loopback there, so a server
on the host's loopback is unreachable (as for opencode); a server on
another address needs that address in `qwen-server.nix`.

## What still leaves the machine

Only the requests to the configured address, unless asked for by hand:
`/share` uploads a session (a GitHub gist, or pi's Radius service when
logged in), `pi install` and `pi update` fetch from npm or git, `/login`
talks to the provider it names.

## Check

`checks.pi` (`nix build .#checks.x86_64-linux.pi`; in `nix run .#gate`)
runs the installed wrapper with the home-manager files against
`opencode/fake-openai.py` on `127.0.0.1:8080`, every other host through the
fake as a proxy that records and refuses it. It asserts the default model
and request body, every thinking level's effort, a `bash` tool call that
runs with the agent's git identity and the reasoning sent back, and that
the config links are unchanged.
