# pi with Qwen

[pi](https://pi.dev) is a third coding agent next to Claude Code and
opencode, on the same model: Qwen4-35B-A3B from an OpenAI-compatible server
this repository does not run. pi has **no permission system**: it runs every
command the model decides on ([Safety](#safety)).

Package: nixpkgs `pi-coding-agent` (1.8.0 in the locked nixpkgs,
`portable/VERSIONS`). Module: `home/flodet/_shared/components/pi`, on the
workstations (imported next to opencode in `home/flodet/_shared/desktop.nix`).
The server's facts are in `home/flodet/_shared/components/qwen-server.nix`,
shared with opencode. Why: [ADR 0014](adr/0014-opencode-qwen4.md).

## What you need

A running Qwen server at `http://127.0.0.1:8080/v1`. What it must do:
[opencode.md, The Qwen server](opencode.md#the-qwen-server). pi is untested
against a real server; `checks.pi` tests pi's side against a fake one.

## Use it

```sh
pi                   # session in the current project, qwen/qwen4-35b-a3b, thinking level low
pi -p "say hi"       # one answer, then exit: an answer means the server works
pi --list-models     # lists qwen4-35b-a3b (from the config, also without a server)
```

In a session, `Shift+Tab` changes the thinking level and `/model` the model,
both for the session only ([Config](#config)).

Projects' `AGENTS.md` and `CLAUDE.md` load as context. pi gets no global
rules, agents or skills from Claude Code's files (opencode's rendering is
written for opencode's tools).

Another server address: change `url` in `qwen-server.nix` and run `update` (pi
reads no environment variable for it, [Config](#config)).

## If something goes wrong

| You see                                                    | Probable cause                                               | What to do                                                           |
| ---------------------------------------------------------- | ------------------------------------------------------------ | -------------------------------------------------------------------- |
| `Connection error.: connect ECONNREFUSED 127.0.0.1:8080`   | no server at the configured address                          | start the server; `curl http://127.0.0.1:8080/v1/models` must answer |
| the same in a repository jail, with the server on the host | `127.0.0.1` inside a jail is the jail's own loopback         | use a server on another address ([In a jail](#in-a-jail))            |
| `Invalid URL`                                              | `baseUrl` in `models.json` is not a URL (`"$QWEN_BASE_URL"`) | write the address itself                                             |

The server-side failures (tool calls or `<think>` as text, empty answers,
context errors) are the same as for opencode:
[opencode.md, If something goes wrong](opencode.md#if-something-goes-wrong).

## Safety

pi has no permission system: it runs every command, edit and write the
model decides on, with the user's rights (pi's own `docs/security.md`).
Claude Code's and opencode's deny lists (`git push`, `sudo`,
`nixos-rebuild`, `~/.ssh`, ...) have no counterpart here. Run it in a
repository jail ([jail.md](jail.md)) for anything but a trusted task.

## How it works

Reference, for changing the config or debugging it.

### Config

Nix owns two read-only links in `~/.pi/agent`, from `config.nix`. Sessions,
`auth.json` and the rest of the directory stay pi's.

| File            | What                                                                                                                       |
| --------------- | -------------------------------------------------------------------------------------------------------------------------- |
| `models.json`   | the one provider `qwen`: `http://127.0.0.1:8080/v1`, `openai-completions`, the model with its context, output and sampling |
| `settings.json` | `defaultProvider` `qwen`, `defaultModel`, `defaultThinkingLevel` `low`, `enabledModels` `qwen/*`                           |

- pi reads both in place. A change made in the TUI is not saved (the file is
  read-only) and lasts for the session.
- A project's `.pi/settings.json` still applies after pi asks to trust the
  project.
- The address is written in. pi does not read an environment variable in
  `baseUrl` (tried on 1.6 and 1.8: `"$QWEN_BASE_URL"` gives `Invalid URL`).
  So unlike opencode's `QWEN_BASE_URL`, another address is a change to `url`
  in `qwen-server.nix`.
- The wrapper sets `PI_OFFLINE=1`: no model catalog refresh or other network
  traffic at startup (pi 1.7 removed its telemetry, so there is none left to
  switch off).
- The wrapper also sets the agents' git identity from Claude Code's
  `settings.json` (`GIT_*`): pi commits as the agent, unsigned.

### What it sends

The same request as opencode (asserted by `checks.pi`):

- `model` `qwen4-35b-a3b`, `max_tokens` 32768 (not `max_completion_tokens`),
  the model card's sampling (`temperature` 1.0, `top_p` 0.95, `top_k` 20,
  `min_p` 0), streamed, with pi's tools (`read`, `bash`, `edit`, `write`).
- Thinking through the chat template (`thinkingFormat: "chat-template"`):
  `chat_template_kwargs: {"enable_thinking": true, "reasoning_effort": "low", "preserve_thinking": false}`;
  no top-level `reasoning_effort`.
- Each thinking level maps to an effort Qwen4's template takes (it raises an
  error on any other, such as `medium`):

  | pi level         | `reasoning_effort`                             |
  | ---------------- | ---------------------------------------------- |
  | `off`            | `off`, with `enable_thinking: false`           |
  | `minimal`, `low` | `low` (all but `off`: `enable_thinking: true`) |
  | `medium`, `high` | `high`                                         |
  | `xhigh`, `max`   | `xhigh`                                        |

  `minimal`, `medium` and `max` are mapped to `null` in `models.json`, which
  pi clamps to a neighbour.

- The thinking streamed as `reasoning_content` comes back on the assistant's
  turn. With `preserve_thinking: false` the template drops it from turns
  before the last user message.

### pi on any system

`portable/pi/` holds the same `models.json` and `settings.json` as plain
files, to copy into `~/.pi/agent/` (Windows: `%USERPROFILE%\.pi\agent\`) on
a machine without Nix. [portable/README.md](../portable/README.md) says how
to install pi in the version they are checked with (`portable/VERSIONS`).
They are indented by jq, written by `nix run .#portable` from
`components/pi/config.nix` and compared by `checks.portable`.

The copy lacks the wrapper: set `PI_OFFLINE=1` in the environment. Without
the `GIT_*` identity, pi commits as the user's own git config says.

### In a jail

The jail home gets `models.json` and `settings.json` from the home-manager
generation like every home-manager file; sessions stay in the jail home.
The address `127.0.0.1:8080` is the jail's own loopback there, so a server
on the host's loopback is unreachable (as for opencode). A server on another
address needs that address in `qwen-server.nix`.

### What still leaves the machine

Only the requests to the configured address, unless you ask for more by
hand:

- `/share` uploads a session (a GitHub gist, or pi's Radius service when
  logged in);
- `pi install` and `pi update` fetch from npm or git;
- `/login` talks to the provider it names.

### Check

```sh
nix build .#checks.x86_64-linux.pi   # also part of nix run .#gate
```

`checks.pi` runs the installed wrapper with the home-manager files against
`opencode/fake-openai.py` on `127.0.0.1:8080`. Every other host goes through
the fake as a proxy that records and refuses it. It asserts the default
model and request body, every thinking level's effort, a `bash` tool call
that runs with the agent's git identity and the reasoning sent back, and
that the config links are unchanged. A failed assertion prints `FAIL:` and
what failed.
