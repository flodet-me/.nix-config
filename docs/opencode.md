# opencode with Qwen

[opencode](https://opencode.ai) (nixpkgs `opencode`, 2.3 in the locked
nixpkgs) is a second coding agent next to Claude Code: it works on its own,
on one model, Qwen4-35B-A3B served by llama.cpp's `llama-server` on the same
machine ([Local Qwen 4](#local-qwen-4-theory-untested), untested theory).
Its config also comes as a portable copy for Linux, macOS and Windows
(`packages.opencode-portable`). Why this agent and this setup:
[ADR 0009](adr/0009-opencode-second-harness.md); the local server and the
portable copy: [ADR 0013](adr/0013-opencode-local-llama-server.md); Qwen4
and its llama.cpp: [ADR 0014](adr/0014-opencode-qwen4.md).

Module: `home/flodet/_shared/components/opencode` (workstations, imported
next to claude-code in `home/flodet/_shared/desktop.nix`).

## Using it

```sh
opencode                  # TUI in the current directory
opencode run "<prompt>"   # one prompt, answer on stdout
opencode models           # lists qwen/qwen4-35b-a3b, nothing else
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
| `~/.config/opencode/opencode.json`            | `settings` in `config.nix` (provider, model, policies, permissions, MCP)                                                                          |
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
| `QWEN_BASE_URL`, a default only              | the Qwen server's address, `http://127.0.0.1:8080/v1` unless the shell sets another ([Local Qwen 4](#the-address-and-the-model))                                                                                                    |
| `GIT_*` of `claude-code/settings.json` `env` | every opencode session (TUI, `!` commands, `run`, the background service) commits as the agent, unsigned (`Merge Goblin`, `commit.gpgsign=false`), as Claude Code does; a running service takes it after `opencode service restart` |

## Agents and skills

The factory works under opencode as under Claude Code, from the same facts:
`from-claude.nix` generates opencode's files from Claude Code's
(`home/flodet/_shared/components/claude-code`), rendered for a small local model:
what exists only in Claude Code is removed, and numbered procedures are
added ([ADR 0011](adr/0011-opencode-qwen-rendering.md)). To change an agent,
the factory skill or the rules, edit the Claude Code file; the next switch
regenerates both (opencode: `opencode service restart`). Preview without a
switch:
`nix eval --raw .#nixosConfigurations.desktop.config.home-manager.users.flodet.xdg.configFile.'"opencode/agents/reviewer.md"'.text`.

- **Agents** (`agents/<name>.md`, opencode 2.3's V2 Markdown format): the
  frontmatter is rebuilt, the body rendered. `description` as is; `mode:
subagent`; `model: inherit` becomes `qwen/qwen4-35b-a3b`; `maxTurns`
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
    plugin-ranking rule, the superpowers paragraph of the factory,
    impeccable's audit step) or replaces it; a block that two keys hit
    fails the evaluation;
  - `mapping` rewrites names and phrases: `run_in_background` → the shell
    tool's `background: true`; `SendMessage` → the `subagent` tool with the
    agent's `sessionID`; "die at 10 minutes" → their timeout (2 minutes);
    `.claude/agents/` → `.claude/agents/` or `.opencode/agents/` (skills
    likewise: opencode loads a project's `.opencode` ones, the note says to
    read the `.claude` ones by hand); the Codex,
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
(the procedures instead), ponytail,
impeccable or `run` skill; the factory builds one item at a time; no `isolation`
option (the factory makes its worktrees itself anyway); asks in `opencode
run` are rejected; one model for everything; a project's `.claude` agents and
skills (an agent override, a skill the `## Factory` Skills line names) are not
loaded (`OPENCODE_DISABLE_CLAUDE_CODE`): the note tells the agent to read such
a file and follow it, and to pass an override's text to the subagent.

## Local Qwen 4 (theory, untested)

Nothing in this section was run with the model: no model was downloaded, no
real session tried (G-24: the user reports later). The server was started
once on the GGUF's real header over zero weights (the first 32 MiB of each
file, the rest sparse): that proves the llama.cpp version, the flags, the
chat template and the memory the cache takes, not a single answer. Every size and
speed is an estimate; `checks.opencode` only proves opencode's side against a
fake server.

### The address and the model

opencode's only provider, `qwen`, is llama.cpp's `llama-server` on the same
machine, `http://127.0.0.1:8080/v1` (`url` in `config.nix`, the one place it
is set). The model id is `qwen4-35b-a3b`, which `llama-server --alias
qwen4-35b-a3b` answers in `/v1/models`; opencode's model is
`qwen/qwen4-35b-a3b`, for sessions, titles (`agents.title`) and the agents. No
API key.

The home-manager config reads the address from `QWEN_BASE_URL`
(`"baseURL": "{env:QWEN_BASE_URL}"`: opencode 2.3 substitutes `{env:NAME}`
when it loads a config; an unset one gives an empty string,
`core/src/config/variable.ts:29`, so an empty `baseURL`), so the wrapper
defaults the variable to `url`, and the portable copy has the literal URL. Another address without Nix:

```sh
export QWEN_BASE_URL=http://192.168.1.20:8080/v1
opencode service restart   # the background service keeps the environment it started with
```

`checks.opencode` runs the whole home-manager case through that variable,
with the fake server on a non-default port. The portable copy has `url`
written in; change it there in `opencode.json`.

What opencode sends (read from opencode 2.3's source, asserted by
`checks.opencode` against a fake server that answers as llama-server does:
`reasoning_content` deltas first, tool calls split over chunks,
`finish_reason: "tool_calls"`):

- **Thinking on, low effort** (ADR 0013): every request carries
  `chat_template_kwargs: {"enable_thinking": true, "reasoning_effort": "low",
"preserve_thinking": false}` (the model's `body` in `config.nix`, merged
  into each request body, `core/src/model-resolver.ts:303`), switches of the
  GGUF's own chat template. Off is `enable_thinking: false` with
  `reasoning_effort: "off"` there (the template raises an error on `false`
  with `low`), and the card's non-thinking sampling.
- **Earlier turns' thinking dropped**: opencode sends each assistant turn's
  `reasoning_content` back (a set `reasoningField` requires it); with
  `preserve_thinking: false` the template renders it only for the turns
  after the last user message (the current tool loop; tool results do not
  count as one) and drops it from older ones, so old thinking does not fill
  the 65536 context. Unset, the template keeps all of it. llama-server's
  `--reasoning-preserve` (default on) sets the same template switch to true
  before a request's kwargs, which then win (`common/chat.cpp`, v1.1.1);
  the command below also passes `--no-reasoning-preserve`, so a
  client without the kwarg gets the same.
- **No thinking variants**: `capabilities.reasoning` is `{supported: true}`
  with no `effort` list, so opencode 2.3 makes no variants
  (`core/src/variant.ts`, `config/plugin/provider.ts`) and the TUI offers
  none; the default run's requests carry no top-level `reasoning_effort`
  (asserted; a picked variant is read from the source, not run), which
  would override the kwarg. Adding efforts there would create variants
  that send it; Qwen4's template accepts `xhigh`, `high` (its default),
  `low` and `off` and raises an error on any other value, such as `medium`,
  and on `off` together with `enable_thinking: true`.
- **Sampling** from the model card for thinking: `temperature` 1.0, `top_p`
  0.95, `top_k` 20, `min_p` 0, in the same `body`; opencode sends no
  temperature of its own.
- **Reasoning**: llama-server's `--reasoning-format deepseek` streams the
  thinking as `reasoning_content`, which opencode reads
  (`compatibility.reasoningField`) and sends back with the assistant's turns.
- **`max_tokens`** (`compatibility.maxTokensField`; opencode would send
  `max_completion_tokens` to a server it does not know): at most `output`,
  32768, less when the context has less room. Thinking counts against it (a
  write-up saw 8192 used up by thinking, opencode then ended without an
  answer); `--reasoning-budget 8192` on the server caps the thinking.
- **Text only** (`capabilities.input`): opencode tells the model it cannot
  read an image instead of sending one (the server runs `--no-mmproj`).
- **Timeouts**: `headerTimeout` 1800000 ms (default 300000) for a cold long
  prompt; between stream chunks opencode waits 900000 ms by default.

The context in the config, `context` in `config.nix`, is an assumption:
65536 tokens; llama-server's `--ctx-size` must be at least that. opencode
(2.3, read from its bundled code, not tried) compacts a session at `context`
minus the larger of 15% and 16000 tokens, and asks for at most the room left,
so a prompt at that size still gets a reply of about 15000 tokens. `checks.opencode`
keeps `AGENTS.md`, the largest agent and the factory skill together, at
bytes / 3 as tokens (conservative), within a fifth of `context`, which leaves
the rest for opencode's own prompt and tools and the work. grill-me is not
added: it loads with the factory, in a session that holds no agent, and the
check keeps it smaller than the largest agent.

### The model file

[unsloth/Qwen4-35B-A3B-GGUF](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF)
at revision `400b9113d44de8dfb8541a690aebbeaf8f597d3b` (sizes and sha256
from the Hub's API at that revision; sizes in GB of 10^9 bytes). Each
quantization is two files in its own folder: `…-00001-of-00002.gguf`, the
model, and `…-00002-of-00002.gguf`, the n-gram table (11.5 GB, the same file
for every quantization below). The model is a mixture of experts: 3B of its
35B parameters work per token, so the server keeps the experts that do not
fit on the GPU in system RAM (`--fit`, below), where each token reads only
the few it routes to. The n-gram table is read from disk as needed (llama.cpp's
`--lazy-mode auto`: the log says "lazy read enabled"), not held in memory.
Pick by GPU memory plus the system RAM free for the model (Apple: the
unified memory). On top comes about 1 GiB for 65536 tokens of context, as
loaded: KV cache 680 MiB (only 10 of its 40 layers keep one, 2 KV heads of
256, `q8_0`), the sparse-attention indexer 170 MiB, the recurrent state
63 MiB, plus the compute buffer. Every fit below is an **estimate**:

| GPU + free RAM (estimate)                    | Folder and first file (`Qwen4-35B-A3B-…`) | Size    | sha256 of the first file                                           |
| -------------------------------------------- | ----------------------------------------- | ------- | ------------------------------------------------------------------ |
| 16 GB, tight                                 | `UD-IQ2_XXS/…-UD-IQ2_XXS-00001-of-00002`  | 11.9 GB | `a3279790ac5ed52479275f9d7877f473f98261620541184d51a46d4414e2cc3b` |
| 24 GB                                        | `UD-Q3_K_XL/…-UD-Q3_K_XL-00001-of-00002`  | 19.4 GB | `8f74f0d5a9dda914c5dc2046249002d529cdbb84155559514921779d68b61810` |
| 32 GB, a 48 GB Mac                           | `UD-Q4_K_XL/…-UD-Q4_K_XL-00001-of-00002`  | 24.7 GB | `df7f699db92f4950ec820c89925eb40d912ea6a4c3f0388610b37ffe8a9421e6` |
| 8 GB GPU + 32 GB RAM (the desktop, RTX 3070) | `UD-Q3_K_XL`, experts in RAM              | 19.4 GB | as above: **unmeasured**                                           |
| every row: the second file                   | `…-00002-of-00002`                        | 11.5 GB | `419b93856e79a6f2338160d98d3b6b75042c57786af92c3010405b7b808dc4b4` |

The desktop: the server puts what is not an expert (attention, shared
experts, embeddings) and as many experts as fit on the 8 GB card and the
rest in RAM; with the desktop session running, about 20 to 23 GB of its 31 GiB
are free, so `UD-Q4_K_XL` would be tight. `--cache-ram 0` keeps
llama-server's prompt cache (up to 8192 MiB of RAM by default) from
competing with the experts. Speed is **unmeasured**.

```sh
rev=400b9113d44de8dfb8541a690aebbeaf8f597d3b q=UD-Q4_K_XL
for n in 1 2; do
  f=Qwen4-35B-A3B-$q-0000$n-of-00002.gguf
  curl -L -o "$f" "https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/resolve/$rev/$q/$f"
done
sha256sum Qwen4-35B-A3B-$q-*.gguf   # macOS: shasum -a 256; Windows: Get-FileHash (PowerShell)
```

On Windows (PowerShell):

```powershell
$rev = "400b9113d44de8dfb8541a690aebbeaf8f597d3b"; $q = "UD-Q4_K_XL"
foreach ($n in 1, 2) {
  $f = "Qwen4-35B-A3B-$q-0000$n-of-00002.gguf"
  curl.exe -L -o $f "https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/resolve/$rev/$q/$f"
}
Get-FileHash "Qwen4-35B-A3B-$q-*.gguf" -Algorithm SHA256
```

The hashes must match the table. Keep both files in one directory: the
server is given the first and loads the second by its name.

### The server

llama.cpp **v1.1.1** (2026-12-04) or newer: Qwen4 support came in build
b12969; the locked nixpkgs' llama-cpp (v1.0.0, build 12359) stops with
`unknown pre-tokenizer type: 'qwen4'`, and nixos-unstable's v1.1.0 predates
it too ([ADR 0014](adr/0014-opencode-qwen4.md)). The command, the same on
every system (every flag checked against `llama-server --help` of v1.1.1;
its default port is 9931, so `--port` stays):

```sh
llama-server -m Qwen4-35B-A3B-UD-Q4_K_XL-00001-of-00002.gguf --alias qwen4-35b-a3b \
  --ctx-size 65536 --parallel 1 --no-context-shift \
  --jinja --reasoning-format deepseek --reasoning-budget 8192 \
  --no-reasoning-preserve \
  --no-mmproj --flash-attn on \
  --cache-type-k q8_0 --cache-type-v q8_0 \
  --host 127.0.0.1 --port 8080
```

`--alias` gives the model id opencode asks for; `--parallel 1` keeps one slot
with the whole context (more slots split it); `--no-context-shift` makes a
too-long prompt an error instead of silently dropping its start; `--jinja`
uses the GGUF's chat template, which carries the tool calls (XML
`<tool_call>` in the template, turned into OpenAI tool calls by the server)
and the thinking switches; `--reasoning-format deepseek` returns the
thinking as `reasoning_content`; `--reasoning-budget 8192` caps it;
`--no-reasoning-preserve` drops earlier turns' thinking (see above);
`--no-mmproj` loads no vision projector; `--flash-attn on` is the faster
attention; the `q8_0` cache types halve the KV cache's memory against f16.
No `-ngl`: the server fits by itself (`--fit` "whether to adjust unset
arguments to fit in device memory", default `on`; `-ngl` default `auto`;
for a mixture of experts it moves whole layers' experts to system RAM
first, `common/fit.cpp`), and `-ngl all` with `--ctx-size` set leaves
nothing to fit, so a card too small for the whole model runs out of memory.
On Windows (PowerShell) the line continuation is `` ` ``.

What was run (v1.1.1 CPU build, the command above on port 18081, the GGUF's
real first 32 MiB over zero weights): the model loads, `/v1/models` lists
`qwen4-35b-a3b` with `n_ctx` 65536, the cache sizes above are its log's,
the template renders opencode's request (tools, a tool call and its result,
the current loop's thinking kept) with `low`, raises on `medium`, and a
chat completion returns `reasoning_content`. The answers of zero weights
are noise: nothing about the model's quality or speed is known.

- **NixOS**: llama.cpp's own Nix expression at v1.1.1, built with this
  flake's locked nixpkgs. It **compiles** on the machine (the CPU build
  took minutes here and is the command below with `useCuda = false`; the
  CUDA one is longer and was only evaluated, not built). For NVIDIA keep `useCuda = true`, for the CPU build
  `false`:

  ```sh
  nix shell --impure --expr 'let
    pkgs = import (builtins.getFlake "git+file://${toString ~/.nix-config}").inputs.nixpkgs {
      system = "x86_64-linux"; config.allowUnfree = true; };
    src = builtins.fetchTree { type = "github"; owner = "ggml-org"; repo = "llama.cpp";
      rev = "1579b02545274244eb159d204218d8dfab37baf0"; # v1.1.1
      narHash = "sha256-TbaztJwADE4M3BsdAQ/tz44UuzHWDRU6uWZWInzjgLw="; };
  in (pkgs.callPackage "${src}/.devops/nix/scope.nix" { llamaVersion = "1.1.1"; }).llama-cpp.override { useCuda = true; }'
  ```

  Once nixpkgs ships llama.cpp with Qwen4 support (newer than v1.1.0),
  `nix shell --inputs-from ~/.nix-config nixpkgs#llama-cpp` after a
  `nix flake update` replaces this.

- **Windows**: the v1.1.1 (or newer) release zip from
  [github.com/ggml-org/llama.cpp/releases](https://github.com/ggml-org/llama.cpp/releases),
  the CUDA build for NVIDIA (with its CUDA runtime zip next to it) or the
  Vulkan build for AMD and Intel; unpack and run `llama-server.exe` (asset
  names change per release: not checked).
- **macOS**: `brew install llama.cpp` (Metal on Apple silicon); check
  `llama-server --version` says 1.1.1 or newer.

Check it before opencode: `curl -s http://127.0.0.1:8080/v1/models` (Windows:
`curl.exe`) should list `qwen4-35b-a3b`.

### opencode on any system: the portable setup

opencode itself, pinned to 2.3.0 (the version the config is checked
with; on these workstations it is already installed, with the home-manager
config). From opencode's own install script and README (not tried
elsewhere):

| System         | Install                                                                   |
| -------------- | ------------------------------------------------------------------------- |
| Linux, macOS   | `curl -fsSL https://opencode.ai/v2/install \| bash -s -- --version 2.3.0` |
| Windows        | `npm i -g @opencode/cli@2.3.0` (or the script above in Git Bash)          |
| any, with Node | `npm i -g @opencode/cli@2.3.0`                                            |

Turn its updates off (`"update": "disable"` is in the portable
`opencode.json`). Its config, rules, agents and skills come from the
flake:

```sh
nix build .#opencode-portable   # result/opencode/ and result/opencode.zip
```

Copy the contents of `opencode/` (or unpack the zip) into opencode's global
config directory, which opencode 2.3 takes as `$XDG_CONFIG_HOME/opencode`,
else `.config/opencode` in the home directory, on every system (its bundled
code, no per-system branch):

| System  | Directory                         |
| ------- | --------------------------------- |
| Linux   | `~/.config/opencode/`             |
| macOS   | `~/.config/opencode/`             |
| Windows | `%USERPROFILE%\.config\opencode\` |

Not on a home-manager machine: there those files are Nix's. The portable copy
is built from the same values as the home-manager config (`config.nix`), with
these differences, all checked by `checks.opencode` (it runs opencode against
the copy, offline, and fails on a Nix store or home path in it):

- the address written in (`url`), no `{env:}`;
- `AGENTS.md` holds the personal rules and the opencode note, not this
  machine's or the jail's lines (they describe NixOS here);
- no MCP server (Playwright here is a Nix store path); to add one, give
  `opencode.json` `"mcp": {"servers": {"playwright": {"type": "local",
"command": ["npx", "-y", "@playwright/mcp@<version>"]}}}` (not tried);
- the deny rules for files in the home directory (path denies outside a
  project) (`~/.ssh`, `~/.gnupg`, ...)
  keep only their relative forms (`.ssh/*`, `*../.ssh/*`): opencode 2.3 does
  not expand `~` in a policy (the check saw such a read from a project
  outside HOME only asked), so outside HOME those reads ask
  (`external_directory`) instead of being blocked;
- no wrapper: set `OPENCODE_DISABLE_MODELS_FETCH=1`,
  `OPENCODE_DISABLE_CLAUDE_CODE=1` and `OPENCODE_DISABLE_FREE_MODELS=1` in
  the user's environment (Windows: `setx NAME 1`) to get the same switches
  ([Config](#config));
- no git identity: the agents commit as the user's own git config says (here
  they commit as the agent, unsigned).

The provider deny (every provider but `qwen`), the reserved shell denies
(`git push`, `sudo`, `nixos-rebuild`, ...) and the integration and web
search denies are the same in both; `checks.opencode` asserts them.

Then, with the server running: `opencode models` lists `qwen/qwen4-35b-a3b`,
and `opencode` in a project starts a session.

### If it fails

| Symptom                                                | Likely cause and fix                                                                                                                                     |
| ------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `<tool_call>` or `<function=` as text in an answer     | the server did not parse tool calls: start it with `--jinja`, from v1.1.1 or newer, with the GGUF's own template (no `--chat-template`)                  |
| `<think>` text in the answer                           | `--reasoning-format deepseek` missing                                                                                                                    |
| an empty answer, `opencode run` exits 0                | thinking used up `max_tokens`: check `--reasoning-budget`, or turn thinking off (`enable_thinking: false`, `reasoning_effort: "off"` in `opencode.json`) |
| a timeout before the first token                       | a cold long prompt on partial offload: raise `headerTimeout` in `opencode.json`, lower `--ctx-size` or use a smaller quantization                        |
| a context error (`exceeds the available context size`) | `--ctx-size` below the config's `context` (65536), or `--parallel` above 1 splitting it                                                                  |
| `opencode models` lists nothing or connection refused  | server not on `127.0.0.1:8080` (`curl /v1/models`), or a different `QWEN_BASE_URL`; `opencode service restart` after changing it                         |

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

Nothing by itself: the flake check proves it for `opencode models` and
`opencode run` (the TUI is not covered), with the home-manager config and the
portable copy.
What can, only when used: `webfetch` (asks), the shell
tool (the model's commands), Playwright's browser, plugins or providers a
project config adds as npm packages (fetched from npm when such a project is
opened), the built-in `prettier`, `oxfmt` and `biome` formatters once a
project config turns formatters on (fetched from npm when its `package.json`
or `biome.json` asks for them), and `opencode upgrade` by hand. A project's `opencode.json` can
point `providers.qwen.settings.baseURL` somewhere else (policies allow or
deny a provider by its id, not its address), and so can `QWEN_BASE_URL` in
the environment, so a session in an untrusted
repository can send its prompts and files to the address that repository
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
  jail has (there is no egress allowlist). But the jail clears the
  environment, so `QWEN_BASE_URL` is the wrapper's default,
  `127.0.0.1:8080`, which inside is the jail's own loopback: llama-server on
  the host's `127.0.0.1` is unreachable from every jail (`.jail`'s `port`
  forwards only from the host into the jail). In a jail, serve the model on
  another address (of the host or another machine) and set it in the
  project's `opencode.json` (`providers.qwen.settings.baseURL`), or run
  llama-server inside the jail (not tried).
- **Rules**: `AGENTS.md` carries Claude Code's lines for jails
  (`claude-code/jail.md`): when a port or a path outside the repository is
  unreachable and `$JAIL` is set, edit `.jail` and tell the user.

The jail VM test (`checks.jail`) starts opencode there against a fake Qwen
started inside the same jail on `127.0.0.1:8080`, with the generated config
unchanged (`{env:QWEN_BASE_URL}`, the wrapper's default): the reply arrives, the
request goes to `127.0.0.1:8080` for `qwen4-35b-a3b` with the personal rules
and the jail lines, writing, removing and renaming the config files fail,
a command that starts the service on the host (`session list`) leaves no
registration and `opencode service start` fails, a `git push` tool call is blocked by
policy, a second one-off of the same jail lists its sessions while the jail
of a clone and the host list none, the host's service (running on its port
meanwhile) is unreachable inside and keeps its PID, and once it stops, the
host does not reach a server the jail runs on the same port.

## Check

`checks.opencode` (flake, offline sandbox, a few minutes): the desktop's
installed `opencode`, twice: with its home-manager config as linked, the
address coming from `QWEN_BASE_URL` set to a fake OpenAI-compatible server on
a free port (`fake-openai.py`, also the HTTP(S) proxy for every other host),
and with the portable copy (`packages.opencode-portable`), the fake on its
written-in address `127.0.0.1:8080`. It asserts the address (`{env:QWEN_BASE_URL}`
with the wrapper's default `127.0.0.1:8080/v1`, or that address written in)
and model `qwen/qwen4-35b-a3b` in the config (also for session titles), the one
provider and its two provider policies, no key and no `Authorization` on any
request, that every agent request carries tools, `max_tokens` (within
`output`, not `max_completion_tokens`) and the thinking switches
(`chat_template_kwargs`), that the fake's streamed `reasoning_content` comes
back on the assistant's turn and its tool calls, split over chunks as
llama-server sends them, run, that the model is text-only with its reasoning
field and header timeout, that both configs keep the provider, integration,
web search and reserved shell denies, that the portable copy is plain files with no `/nix/store` or home
path and no `~/` path rule (opencode does not expand it),
the config against the schema opencode ships (`share/config.json`), that
`opencode models` lists only `qwen/qwen4-35b-a3b`, that every request of
`opencode run` is a `POST /v1/chat/completions` to the fake for the
model (no other host, no models.opencode.ai), that the system
prompt carries the personal rules and nothing from a decoy `~/.claude`, that
`opencode debug agents` lists `implementer`, `reviewer` and `ux-reviewer` as
subagents on that model with their steps and `edit` rule, that the
generated files hold no Claude Code tool name, no Claude-only name (Codex,
superpowers, impeccable, the `run` skill, ...) and no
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
MCP server connects (home-manager config only), that opencode wrote nothing into its config directory
but `service.json`, and that neither the CLI's nor the service's log shows a
config warning. A positive control runs opencode without the wrapper first
and asserts the proxy saw its models.opencode.ai fetch, so "no other host"
means opencode does go through the proxy.

```sh
nix build -L .#checks.x86_64-linux.opencode
```
