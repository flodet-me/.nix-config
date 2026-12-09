# 0013: opencode on a local llama-server, with a portable config

- Status: accepted, implemented as untested theory (G-24 T1)
- Date: 2026-12-01
- Decided by: agent
- Replaces the server assumption of [ADR 0009](0009-opencode-second-harness.md)
- Its model (Qwen3.8-27B) and its server part (the llama-server command,
  model files and memory fits) are withdrawn by
  [ADR 0014](0014-opencode-qwen4.md): the repository holds only the
  clients; the portable copy and the thinking switches stay

## Context

ADR 0009 assumed Qwen3.8-27B on a self-hosted server (`qwen:8000`, a vLLM
recipe), which never existed; G-23's free hosted stand-in no longer
served the model and was withdrawn. G-24: opencode on a
local Qwen3.8-27B, "a theory" the user tries later, "runnable on any system
even windows with opencode". Not in scope: a smaller model, a hosted
provider, a NixOS service for the server.

## Options

1. vLLM on a server, as in ADR 0009: Linux and a large GPU only; no server
   exists.
2. llama.cpp's `llama-server` with a GGUF quantization on the user's own
   machine: one binary for Linux, Windows (CUDA, Vulkan) and macOS (Metal),
   OpenAI-compatible, tool calls through the model's chat template
   (`--jinja`), quantizations from 9.9 GB up, partial GPU offload.
3. Ollama or LM Studio: also cross-platform, but one more daemon or GUI and
   their own model stores and ids; the pinned GGUF and the flags would be
   hidden behind them.

For the config on other systems: home-manager exists only on Linux (and
macOS with nix-darwin, not here); a copy of the generated files works with
any opencode.

## Decision

Option 2. opencode's one provider `qwen` is `http://127.0.0.1:8080/v1` with
the model id `qwen3.8-27b` (llama-server's `--alias`); the documented command,
the pinned GGUF revision and a quantization per memory size are in
[opencode.md](../opencode.md#the-qwen-server). The home-manager
config reads the address from `QWEN_BASE_URL` (opencode's `{env:}`), which
the wrapper defaults, so another address needs no Nix. `config.nix` holds
every setting once; home-manager links its files, and
`packages.opencode-portable` writes them as plain files (and a zip) for
`~/.config/opencode` on any system (opencode 2.3 uses that directory on
Windows too). The `opencode.provider` switch is gone with the second
provider. Amended 2026-12-10: the portable files are committed in
`portable/opencode` (with pi's in `portable/pi`), written by
`nix run .#portable` and compared by `checks.portable`, so another machine
needs no Nix to get them; the zip is gone.

### First try with the real model (G-24 hardening)

What opencode 2.3 sends was read from its source and is asserted by
`checks.opencode` against a fake server in llama-server's dialect:

- **Thinking on, low effort**, through the request `body`'s
  `chat_template_kwargs` (`enable_thinking`, `reasoning_effort`,
  `preserve_thinking`), which opencode 2.3 merges into every request and the
  GGUF's template reads.
  Options: off (a write-up: 9 of 10 tasks passed, no risk of thinking
  eating the answer) or on at low effort (better multi-step plans, the
  model's default mode). On, because the risk that made off safer, thinking
  using up `max_tokens`, is bounded twice: `output` 32768 instead of 16000
  and the server's `--reasoning-budget 8192`. Off is one line
  (`enable_thinking = false`), named in the docs' failure table.
- Sampling of the model card's thinking mode in the same `body` (opencode
  sends no temperature); `reasoningField` `reasoning_content` and
  `maxTokensField` `max_tokens` (opencode's default for an unknown server is
  `max_completion_tokens`); text-only input (the server runs without the
  vision projector); `headerTimeout` 30 minutes for a cold prompt on partial
  offload.
- **Earlier turns' thinking dropped** (`preserve_thinking: false`): with
  `reasoningField` set opencode replays every assistant turn's
  `reasoning_content`, and the template, with the switch unset, renders all
  of it, filling the 65536 context over a long session. False keeps the
  thinking of the turns after the last user message (the running tool loop)
  and drops older ones; the cost is a model that cannot reread its old
  reasoning, only its answers. llama-server's `--reasoning-preserve`
  (default on) sets the switch to true before the request's kwargs override
  it (`common/chat.cpp`, build 12359); the command adds
  `--no-reasoning-preserve` so the server agrees.
- **No thinking variants**: `capabilities.reasoning` lists no efforts, so
  opencode 2.3 makes none and sends no top-level `reasoning_effort` (it
  would override the kwarg, and the template raises an error on a value
  other than `low`, `medium`, `high` or `xhigh`); `checks.opencode` asserts
  its absence on the default run; that no variant exists is read from the
  source (`core/src/variant.ts`, `config/plugin/provider.ts`), not run.
- **Memory fit by the server**: llama-server build 12359 has `--fit`
  ("whether to adjust unset arguments to fit in device memory ('on' or
  'off', default: 'on')") and `-ngl` ("max. number of layers to store in
  VRAM, either an exact number, 'auto', or 'all' (default: auto)"). The
  command sets no `-ngl`, so the server fits the layers to the card (8 GB on
  the desktop); `-ngl all` with `--ctx-size` set fits nothing and runs out
  of memory where the model does not fit whole.
- The generated-text budget (a fifth of the 65536 context) is unchanged.

## Consequences

- Nothing about the model is measured: sizes and fits are estimates, the
  desktop's 8 GB GPU is expected slow. The user's first run is the test.
- The portable copy has no Playwright MCP server, no machine or jail rules,
  no wrapper switches or git identity (documented per system), and its
  home-directory deny rules keep only relative forms: opencode 2.3 does not
  expand `~` in a policy, so outside HOME those reads ask instead of being
  blocked. `checks.opencode` fails on a Nix store or home path in it.
- A jail clears `QWEN_BASE_URL` and cannot reach the host's loopback: in a
  jail the server needs another address, set in the project's config.
- `checks.opencode` runs the home-manager config through `QWEN_BASE_URL` and
  the portable copy at its written-in address, both against the fake server.
