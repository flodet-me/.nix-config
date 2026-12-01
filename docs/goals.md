# Goals

Open goals only (factory skill: goal, Accept lines, items, status). A goal
leaves this file in the commit that finishes it (`factory: G-<n> done`), so
the finished ones are in git history:

```sh
git log --oneline -- docs/goals.md          # every goal, item and done commit
git show fc929d4:docs/goals.md              # G-1 to G-6, the last full version
git log -p --grep 'G-<n>' -- docs/goals.md  # one goal's history
```

## G-15 Neovim as the IDE (status: done)

Goal: "Do them and only use supported and update packages." (the suggestions of 2026-11-29: editor basics,
formatting through treefmt with inline lint, C# and Rust tooling with tests, Git, tasks and terminal; project
specifics stay in each project's repo)

Accept:

- `nix build .#checks.x86_64-linux.neovim -L` passes and drives each new feature in tmux: Tab accepts a completion,
  a diagnostic shows inline and in the quickfix error list, a code action is listed, inlay hints are on, grug-far
  opens, a gitsigns hunk key works, a tasks build fills the quickfix, the terminal toggles, neogit opens, a Rust test
  runs from neotest; the start sheet still fits 80x24 and F5 still offers the build-and-debug entries.
- Saving a file in a project with `treefmt.toml` gives the same bytes as `nix fmt` (checked for `.rs`, `.lua`, `.nix`,
  `.sh`, `.md`); typos and markdownlint findings show inline.
- C#: on a copy of `~/Projects/app`, the easy-dotnet test runner lists and runs the tests; no `dotnet tool install`
  runs (the tool comes from Nix).
- Every added plugin is in the locked nixpkgs, not archived, and had an upstream commit since 2026-05-29
  (docs/neovim.md lists them with that date).
- `nix run .#check -- --jail` and `nix run .#gate` pass; `docs/neovim.md` and the cheat sheet describe the new keys.

Not in scope: replacing plugins already installed (`direnv-vim`, `which-key-nvim`: older than the criterion, listed
as a question); AI completion (needs an online service); debugging in the Windows VM; the templates repo (its own
goal there, after this one); `nix flake update` (reserved).

Assumptions:

- "Supported and updated": in the locked nixpkgs, not archived upstream, an upstream commit in the last 6 months.
  That rules out `diffview-nvim` (2024), `toggleterm-nvim` (2025-03), `trouble-nvim` (2025-10), `overseer-nvim` and
  `snacks-nvim` (2026-05-24/25): the error list is the built-in quickfix plus fzf-lua, the terminal and tasks are
  own Lua, diffs are `codediff.nvim` or the built-in `nvim.difftool`.
- Project specifics (servers, formatters, debugger, test tools, treefmt.toml, .nvim.lua) stay in the project.

| Item | What                                                                                                                                                                                                                | Status | Commit  |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------- |
| I1   | Editor basics: completion (Tab, ghost text, snippets, cmdline), diagnostics inline and in quickfix, code action hint, inlay hints, pickers, grug-far, gitsigns keys, dropbar, treesitter-context, undotree/difftool | done   | e5aec7c |
| I2   | Formatting through treefmt (conform.nvim), typos-lsp and markdownlint inline                                                                                                                                        | done   | a541a3f |
| I3   | Rust: rustaceanvim (code lens, runnables), crates.nvim, neotest                                                                                                                                                     | done   | 5baa72f |
| I4   | Git: neogit with a maintained diff view                                                                                                                                                                             | done   | 3343a63 |
| I5   | Tasks and terminal: build into quickfix, project check, toggle terminal                                                                                                                                             | done   | ca851d0 |
| I6   | C#: easy-dotnet.nvim with the EasyDotnet tool packaged in pkgs/, no self-install                                                                                                                                    | done   | b332c15 |

## G-16 Deterministic formatting for the whole repo (status: done)

Goal: "also apply a formatting that is deterministic and easily doable to this repo, like we already did in
templates. Like every formatting should always result in the same reulst for every file in the repo that has text"

Accept:

- `nix fmt` runs treefmt over every tracked text file; a second `nix fmt` changes nothing (`treefmt --ci` exits 0).
- treefmt.toml starts with `tree-root-file` and `on-unmatched = "fatal"`: a new file type without a formatter fails.
- Excluded only: sops-encrypted `*secrets.yaml`, the generated `.sops.yaml`, `flake.lock`, binaries (`*.png`).
- The flake check `formatting` and `nix run .#check` run `treefmt --ci` (replacing the nixfmt-only check); AGENTS.md
  and docs name `nix fmt`; one reformat commit, listed in `.git-blame-ignore-revs`.
- `nix run .#check -- --jail` and `nix run .#gate` pass, so the reformat changed no behavior.

Not in scope: new linters beyond what formatting needs; a PowerShell formatter that needs pwsh modules outside
nixpkgs (`.ps1` gets the whitespace formatter).

Assumptions: the same formatter set and `fmt-pipe` pattern as ~/Projects/templates (nixfmt, prettier for md/yaml/json,
taplo, shfmt + shellcheck, stylua, ruff for Python, xmlstarlet for XML, GNU sed for text without a language). Runs
after G-15 I3 merges (a repo-wide reformat would conflict with the open Neovim branch); G-15 I4-I6 branch from it.

| Item | What                                                                            | Status | Commit  |
| ---- | ------------------------------------------------------------------------------- | ------ | ------- |
| J1   | treefmt for every text file, check + flake check, reformat commit, blame-ignore | done   | cdbc6b1 |

## G-17 Generic Git LFS support (status: done)

Goal: "add generic support for gitlfs"

Accept:

- On the workstations, git-lfs smudges and cleans wherever git runs: the user's shell, root and system services
  (system git config, `programs.git.lfs` in NixOS) and inside a jail; the jail VM test clones a repository with an
  LFS file from a local `file://` remote and gets the content, not the pointer.
- `jail push` pushes the LFS objects of the pushed commits, from outside the jail, without running hooks or config
  the jail wrote (ADR); the jail VM test: after `jail push` to a local bare remote, a fresh clone outside has the
  content.
- docs (git, jail, testing as needed) say how LFS works here, including Nix: a flake whose own files are in LFS sets
  `inputs.self.lfs = true` (Nix 2.35), an input `?lfs=1` / `lfs = true`; tools that walk files (treefmt
  `on-unmatched = "fatal"`) need LFS paths excluded.
- `nix run .#check -- --jail` and `nix run .#gate` pass.

Not in scope: an LFS server; servers (`moon`, `vps` stay dumb: no git work there); the templates repo (its own goal,
with the G-15 follow-up); GitHub LFS quota.

Assumptions: "generic" means every place git runs on these machines, not one project. git-lfs's standalone `file://`
transfer serves as the offline test remote.

| Item | What                                                                    | Status | Commit  |
| ---- | ----------------------------------------------------------------------- | ------ | ------- |
| K1   | LFS wherever git runs on workstations: system git config, jail; VM test | done   | 42ac0c2 |
| K2   | `jail push` carries LFS objects (ADR); VM test                          | done   | e01042d |
| K3   | docs: LFS on these machines, Nix flakes (`self.lfs`), treefmt excludes  | done   | d33bc20 |

## G-18 UI/UX in the factory (status: done)

Goal: "add skills / agents for ui ux to the factory"; then: "the ux-reviwer does not only review browser but even
other tooling that had an ui, like it coud be a desktop app a terminal or even more"

Accept:

- A read-only `ux-reviewer` agent (`home/flodet/_shared/components/claude-code/agents/`) reviews the UI of one item
  in the running app through Playwright MCP: each changed screen at phone (375 px) and desktop (1280 px) width, light
  and dark where the app has both, keyboard only (focus order, visible focus, no trap), the accessibility tree
  (names, roles, labels), contrast of text, and the empty, loading and error states; it saves screenshots under the
  factory logs and ends with `verdict: merge` or `verdict: fix`.
- The factory skill handles UI items: their Accept lines name screens, states and widths; the implementer leaves
  screenshots; section 5 spawns `ux-reviewer` next to `reviewer` for an item that changes UI; the final report lists
  the screenshots. The implementer and reviewer agents say the same where they touch UI.
- Smoke test: on a scratch static page with planted faults (an input without label, low-contrast text, a focus trap
  or invisible focus, a layout overflowing at 375 px), `ux-reviewer` finds each one, and finds none on the fixed page.
- Terminal: `ux-reviewer` drives a TUI or CLI through `ux-drive` (tmux, no window): 80x24 and a narrow size, light
  and dark terminal palettes, `NO_COLOR` and piped output, `--help`, error messages and exit codes, Ctrl-C, feedback
  on long work; a check with a planted-fault CLI/TUI (meaning only in colour, broken layout when narrow, an error
  without cause or next step, no `--help`) finds each fault and none on the fixed one.
- Linux desktop: `ux-drive` runs a GTK/Qt/Avalonia/Electron app in a headless Wayland compositor (`cage`),
  screenshots (`grim`), keys (`wtype`), the AT-SPI tree (names, roles, focus); small window and 2x scale, light and
  dark, large text; a NixOS VM test with a planted-fault GTK window (unlabelled icon button, no keyboard focus) finds
  both and none on the fixed one.
- Agnostic (user, 2026-11-30: "he should do it agnostic for any repo no matter what is build if it has ui/ux"):
  `ux-reviewer`'s checks are one platform-neutral list (states, sizes, themes, text scaling, keyboard reach and order,
  visible focus, names and roles, contrast, clipping, errors with what/why/next step, feedback, cancel) with evidence
  per check; how to start and drive the UI comes from the project (a `UI:` line in its `## Factory` section) or the
  brief, and the drivers (Playwright, `ux-drive term`, `ux-drive desktop`, or what the project names, e.g. `winvm`)
  are interchangeable means; a UI no driver reaches is reviewed from the implementer's captures and steps, with the
  checks that could not run listed as not checked. No platform-specific driver code for Windows.
- `docs/claude-code.md` describes the UI flow; `nix run .#check` and `nix run .#gate` pass.

Not in scope: a design system or design generation (impeccable already covers that, opt-in per project); visual
regression baselines; opencode (G-19); a live Windows run (the user's VMs and base image stay untouched).

Assumptions: one agent plus factory rules is enough ("skills / agents"); the design skill stays impeccable's. One
`ux-reviewer` for every UI kind, one driver per kind; the drivers come from nix-config (`ux-drive` on the
workstations' PATH), not from the project's dev shell.

| Item | What                                                                               | Status | Commit  |
| ---- | ---------------------------------------------------------------------------------- | ------ | ------- |
| U1   | `ux-reviewer` agent, factory/implementer/reviewer UI rules, smoke test             | done   | e3cf2fc |
| U2   | `ux-drive` with the terminal driver; `ux-reviewer` for TUIs and CLIs; check        | done   | 65b462f |
| U3   | Linux desktop driver (cage, grim, wtype, AT-SPI); VM test                          | done   | 67b0d21 |
| U4   | `ux-reviewer` agnostic: one check list, drivers as means, project `UI:` line; docs | done   | cb9cdc0 |

## G-19 opencode with a self-hosted Qwen 3.8 (status: done)

Goal: "please think about a way to implement open code with Qwen 3.8 remote Modell. Make the harness and config
good"; answers: the model runs on an own server (Qwen3.8-27B, OpenAI-compatible); opencode works "Parallel without
claude code. Needs to work on its own."; no API key for now; the address is a placeholder.

Accept:

- opencode (locked nixpkgs) on the workstations with a Nix-generated, read-only global config: the only provider is
  the self-hosted Qwen (one value: `http://qwen:8000/v1`, model `Qwen/Qwen3.8-27B`), every other provider denied;
  self-update off; nothing downloaded at runtime (LSP servers, models list); Claude Code compatibility off (it reads
  no `~/.claude`); permissions as the personal rules (read-only commands free, `git push`, `nixos-rebuild`/`nh os
switch`, `sops`, `nix flake update`, `sudo` denied; `.env` reads ask); Playwright MCP from nixpkgs.
- It works on its own: global rules (the personal "How I work"), the factory skill and the implementer, reviewer and
  ux-reviewer agents in opencode's format, generated from the same sources as Claude's so they cannot drift.
- A flake check runs `opencode run` against a fake OpenAI-compatible server in the sandbox: the request goes to the
  configured address with the configured model, no other host is contacted, no update runs.
- opencode runs in a jail: config read-only, its state per jail; the jail VM test starts it against a fake server.
- ADR (opencode as a second, independent harness; a self-hosted model), `docs/opencode.md` including the server
  recipe; `nix run .#check -- --jail` and `nix run .#gate` pass.

Not in scope: the model server itself (an RTX 3070 with 8 GB cannot serve the 27B usefully); API keys; other models.

Assumptions: the factory, rules and agents are shared text with per-harness wrappers; opencode 2.3 has background shell
commands and follow-ups to a running subagent, so its factory variant keeps Claude's flow (O2 checked the source).

| Item | What                                                                     | Status | Commit  |
| ---- | ------------------------------------------------------------------------ | ------ | ------- |
| O1   | opencode module: package, config, permissions, rules; sandbox check; ADR | done   | 7c96e33 |
| O2   | factory skill and agents for opencode, generated from the shared sources | done   | 28de9f9 |
| O3   | opencode in the jail; jail VM test                                       | done   | 28999b7 |

## G-20 Language tooling lives in the projects (status: done)

Goal: "I still do not want to have project repo stuff in this config, like dotnet or rust. Just to enable it in the
repos. Should be extensible right?"

Accept:

- nix-config holds no language-specific tooling: no Rust, C#/.NET or TypeScript plugins, packages, settings, keys or
  tests in the Neovim, Claude Code and opencode components (`git grep` for the languages' names in `home/` finds only
  docs that point to the projects); `pkgs/easydotnet` is gone. One named exception: the three language-server
  plugins stay installed but off (`optInPlugins`), because Claude Code loads a project-enabled plugin only when it is
  installed (docs/claude-code.md); their servers leave nix-config.
- Extension points, language-neutral and documented (ADR): a project's dev shell can bring Neovim plugins (a pack
  directory on an environment variable, added to `packpath` when direnv loads) and its trusted `.nvim.lua` sets them
  up; it lists its language servers, build command and markers, debug configurations and test adapters itself;
  Claude Code's language-server plugins are opt-in per project (`enabledPlugins`) with the servers from the dev
  shell; opencode reads the project's own config. A flake check proves the mechanism with a dummy plugin from a fake
  dev shell.
- The templates repo (`~/Projects/templates`) carries the language packs: the `rust`, `dotnet` and `web` templates
  bring their plugins (rustaceanvim, crates.nvim; easy-dotnet.nvim with EasyDotnet and its self-install patched out;
  the TypeScript server), `.nvim.lua` setup, keys and tests; its check passes.
- A copy of `~/Projects/app` with the dotnet pack keeps what G-15 I6 showed (the test runner lists and runs the
  tests, no `dotnet tool install`); a Rust scratch project from the template keeps G-15 I3's features.
- `nix run .#check -- --jail` and `nix run .#gate` pass in nix-config.

Not in scope: changing existing project repos other than through their own goals (they get the pack when the user
asks); new languages.

Assumptions: packs are vendored into each project by its template (a project owns its copy and works in a jail
without other repos), not a shared flake input. The Neovim hooks that stay (dap, neotest `setup_project`, build
command, formatter) are tested with language-free fakes. `pkgs/winvm` (a Windows VM tool) and cache locations in
`desktop.nix` are machine facts, not language tooling.

| Item | What                                                                                         | Status | Commit            |
| ---- | -------------------------------------------------------------------------------------------- | ------ | ----------------- |
| P1   | Extension points in Neovim, Claude Code, opencode; check with a dummy pack; ADR              | done   | 1414dce           |
| P2   | Language packs in the templates repo (rust, dotnet, web), with their tests                   | done   | templates 1a57b8b |
| P3a  | Remove the language tooling from Neovim (plugins, EasyDotnet, init.lua, tests, check inputs) | done   | 2143e23           |
| P3b  | Claude Code LSP plugins opt-in, servers out; language lines out of the shared rules          | done   | 8b69451           |

## G-21 Tune the three coding agents: Claude Code, Codex, opencode with Qwen (status: done)

Goal: "Use the advisor to review and improve the llm (claude, codex and qwen) for coding and overall performance. Use
the best plugins for the best implementation effective token usage. Review also current skills and workflows. Apply
known best practices and respect that qwen 3.8 needs a more detailed instructions compared to claude code and codex.
Please adapt and make them similar but not identical."

Accept:

- Generic (the user, 2026-11-30: "keep it generic in this repo and the details for programming language etc. should
  come from the repo itself. Not for our overall definition"): the shared rules, agents and skills of all three
  harnesses name no programming language, framework or language tool; a project's language, toolchain, commands and
  conventions come from its own `CLAUDE.md`/`AGENTS.md`, dev shell and docs (the templates carry them); a check fails
  on a language name in the generated texts.
- A baseline, measured before any change and again after: per harness, what loads into every session and every
  subagent spawn (rules, skill and agent listings, hook output, preloaded skills), in tokens or bytes, with the
  plugins' cost each; `docs/agents.md` holds the comparison and the rules for adding a plugin (local only, pinned, one
  job, measured cost, hooks read before enabling).
- Claude Code: what loads and is never used is cut (plugins or their skills that the factory replaces or the personal
  rules forbid, overlapping review paths reduced to one per job, documented); no plugin added from memory, each kept or
  added one justified in `docs/agents.md` with its measured cost; the after-measurement is smaller.
- Codex: its rules are generated from the shared facts (machine, jail) plus a terse version of the personal rules it
  lacks today (Deciding, Done, Data), not hand-copied.
- opencode (Qwen 3.8): the same rules and agents, more explicit: Claude-only lines removed instead of negated in a
  note, numbered procedures with stop conditions and report formats for test-first, debugging and verifying before a
  report, the factory in a shape a 27B model can follow, and the generated text fits the configured context with room
  for work; ADR (similar, not identical, replacing ADR 0009's one shared text).
- Skills and workflows (factory, consult-codex, implementer, reviewer, ux-reviewer) reviewed for token use and
  clarity; a changed agent keeps its planted-fault smoke results (faulty: `verdict: fix`, fixed: `verdict: merge`).
- `checks.opencode`, the frontmatter check, `nix run .#check` and `nix run .#gate` pass.

Not in scope: the permission allow and deny lists (open questions to the user); editing `~/.claude` directly; a real
Qwen server (its behaviour stays untested: structural checks only); new MCP servers that need an online service.

Assumptions: "the advisor" is Claude Code's advisor tool, consulted before and after; "similar but not identical":
one set of facts and procedures, rendered per harness (terse for Claude Code and Codex, step by step for Qwen); the
Claude Code and Codex items wait for G-20 P3, which edits the same files. Measured after: the like rows of the implementer and reviewer spawns (scratch fake API); the session and full spawn totals after a switch are computed (docs/agents.md, "After W1"), to confirm with `agents-context` in a fresh session after `update`. The reviewer changed only in frontmatter (`disallowedTools`), so the frontmatter check and the preload probe stand in for its smoke; the ux-reviewer smoke ran its unchanged body through a general-purpose subagent (as U4 did), its verdicts read from the reports it wrote. Codex's rules grew from 3,306 to 5,319 bytes by design (they now carry Deciding, Done and Data).

| Item | What                                                                        | Status | Commit  |
| ---- | --------------------------------------------------------------------------- | ------ | ------- |
| A1   | Baseline: what each harness loads, plugin costs, overlaps; `docs/agents.md` | done   | 7173af2 |
| Q1   | opencode: Qwen variant of rules, agents and factory; ADR                    | done   | 656bcb3 |
| C1   | Claude Code: cut what loads unused, one review path per job, plugin choices | done   | 9fbc28a |
| X1   | Codex: rules generated from the shared facts plus terse personal rules      | done   | d6d0a43 |
| W1   | Skills and agents: token use and clarity, smokes rerun; after-measurement   | done   | 61f6ffc |

## G-22 Optional planning stage: grilling the goal (status: done)

Goal: "Also add an optional planning stage based on the skill grill-me by mattpocock. Should be considered"

Accept:

- A `grill-me` skill, adapted from Matt Pocock's `grill-me`/`grilling` (MIT, source commit and license kept with
  it): the goal's open decisions as a design tree, asked in numbered rounds of the current frontier, each question
  with a recommended answer; facts are looked up by the agent (subagents), never asked; decisions are the user's; it
  ends when the frontier is empty and the user confirms; it names no programming language.
- The factory has an optional planning stage before the items: run when the user asks (`grill-me`, "grill", "plan
  it with me") and offered in one line when the goal has open product decisions or hard-to-reverse choices the user
  did not make; skipped otherwise. Its answers land in the goal's entry in `docs/goals.md` (Decisions), not only in
  the conversation; the personal rules say when it runs (replacing the line about superpowers' `brainstorming`).
- opencode gets the skill and the stage too, with the Qwen detail ADR 0011 asks for (numbered steps, stop condition,
  what to write where); `opencode run`, which cannot ask, skips the stage and says so. Codex gets it if it has skills.
- `checks.opencode`, the frontmatter check, `nix run .#check` and `nix run .#gate` pass; `docs/claude-code.md` and
  `docs/opencode.md` describe it.

Not in scope: Matt Pocock's other skills (`grill-with-docs`, domain modeling, glossary); installing his repository as
a plugin (one vendored, pinned skill instead).

Assumptions: "should be considered" means the factory weighs it for every goal and proposes it when it pays off,
instead of running it always; the stage is part of the factory, not a separate workflow; it waits for G-20 P3b,
which edits the same factory and opencode files. "Codex gets it if it has skills": Codex has a skills directory,
but this repo uses Codex only as a read-only reviewer (consult-codex) and deploys no Codex skills, so it gets none.

| Item | What                                                                          | Status | Commit  |
| ---- | ----------------------------------------------------------------------------- | ------ | ------- |
| R1   | `grill-me` skill and the factory's optional planning stage, in both harnesses | done   | 093a688 |

## G-23 A free hosted Qwen 3.8 for testing opencode (status: blocked)

Goal: "And add a free qwn 3.8 provider for now to test"

Accept:

- opencode has a second provider, Hetzner's free Inference API experiment (`https://inference.hetzner.com/v1`,
  model `Qwen3.8-27B`, the same model as the planned self-hosted server), allowed by the policies next to `qwen`;
  every other provider stays denied, free models stay off.
- One line in `default.nix` chooses the active provider for the default model, session titles and the generated
  agents; it is the hosted one for now, and switching back to the self-hosted server is that one line.
- The token never enters the repository or the Nix store: opencode reads it from `HETZNER_API_KEY`; without it,
  opencode fails with a message that names the variable.
- `checks.opencode` still runs against the fake server only (nothing leaves the machine in the check) and covers
  both provider choices; `docs/opencode.md` says what now leaves the machine (prompts and files to Hetzner), the
  experiment's end date (2026-12-08), its limits, the token setup and how to switch back; `nix run .#check` and
  `nix run .#gate` pass.

Not in scope: storing the token in sops (a human operation); the background service's environment (`opencode
service set` is reserved); a real request to Hetzner from the agent (needs the user's token).

Assumptions: Hetzner is the provider because it is the only one found serving Qwen3.8-27B for free (checked
2026-12-01: OpenRouter's `:free` variant is gone, OpenCode Zen has no free Qwen 3.8, AMD's endpoint does not
resolve); it ends 2026-12-08 ("for now"); the configured context stays 65536 so the generated texts' budget is
unchanged; tool calling and streaming are not documented by Hetzner and stay unverified until the user's first run. Built as: the switch is the default of an `opencode.provider` option (the check and the jail test set it; a let cannot be overridden); the provider id is `hetzner-experiment` (with `hetzner`, opencode's bundled catalog merges in another model); Hetzner's newer Inference API docs list no Qwen 3.8 and models.dev marks it deprecated, so the model may already be gone: the user's first step with a token is `GET /v1/models` (docs/opencode.md). Where the token is created is unverified (probably Hetzner Console → Project → Inference). With the hosted provider active, opencode refuses without the key, inside a jail too (the jail clears the environment). 2026-12-01, after the user's `update`: "hetzner won't work i think any open api available?" Hetzner's Qwen 3.8 is taken as gone; checked that day (models.dev, the providers' endpoints): AMD Token Lab (`https://api.tokenlab.amd.com/v1`, `Qwen3.8-27B`, context 262144, free with the free AMD AI Developer Program, no card, a key valid 30 days, unverified credit terms) is the only free one that fits; Groq's free plan has Qwen3.8-27B but 8,000 tokens per minute, below one opencode request; Cerebras has only a starter credit; OpenRouter and the rest are paid. Hetzner's provider is removed, not kept beside it (one job, one provider). Withdrawn the same day by the user ("remove it, it won't work, but enable a good harness and setup for coding", then: opencode on a local model): G-24 removes the hosted provider; H2's unmerged branch is left for the user.

| Item | What                                                                           | Status  | Commit    |
| ---- | ------------------------------------------------------------------------------ | ------- | --------- |
| H1   | Hetzner's free Qwen3.8-27B as opencode's active provider, one switch           | done    | 4fab8c3   |
| H2   | Replace Hetzner by AMD Token Lab's free Qwen3.8-27B (same switch, key, checks) | blocked | withdrawn |

## G-24 opencode on a local Qwen 3.8, on any system (status: done)

Goal: "remove it, it won't work, but enable a good harness and setup for coding." Then, asked which reading: opencode
on a local model; then "if we cant do 3.8 code then dont do it"; then "Make it a theory, i'll tell you later, make it
runnable on any system even windows with opencode".

Accept:

- The hosted provider (H1: `hetzner-experiment`, its key variable, the wrapper's key check, its docs) is gone;
  no opencode file or doc mentions Hetzner (Hetzner Cloud for the vps stays).
- opencode's only provider is a local OpenAI-compatible server running Qwen3.8-27B; its address has one default
  (loopback) and can be changed without Nix where opencode allows it (shown by checks.opencode).
- A portable opencode setup (config, rules, agents, skills) is a flake package whose files contain no `/nix/store` or
  `/home/<user>` path and work on Linux, macOS and Windows; checks.opencode runs opencode against it offline (fake
  server), as it does the home-manager one.
- `docs/opencode.md` gives, marked as untested theory: how to run Qwen3.8-27B with llama.cpp's `llama-server` on
  Linux (NixOS), Windows and macOS (pinned GGUF repo revision, a quantization per VRAM size, the flags), where to put
  the portable setup on each system, and how to check the server; an ADR replaces ADR 0009's server assumption;
  `nix run .#check` and `nix run .#gate` pass.

Not in scope: running or measuring the model here (the user reports later); a NixOS service for the server; a
smaller or non-3.8 model ("if we cant do 3.8 code then dont do it"); hosted providers.

Assumptions: Qwen3.8-27B (dense, Apache 2.0), GGUF from unsloth/Qwen3.8-27B-GGUF at revision
4af51b3542f775b0a8e4b310bfb3f17e01c306c9 (UD-Q2_K_XL 9.9 GB up to UD-Q4_K_XL 17.6 GB); llama.cpp's `llama-server`
(cross-platform, OpenAI-compatible, tool calls via the model's chat template), default address
`http://127.0.0.1:8080/v1`; context 65536 as before. On the desktop's 8 GB GPU a 27B dense model needs partial
offload and is expected to be slow: recorded as unmeasured. The stopped local-model attempt (Qwen3.6-35B-A3B, L1/L2)
left nothing merged; its scratch download was removed.

First-try hardening (user, 2026-12-01: "I want it to work Frist Ttry with the real model"; from research, checked
against opencode 2.3's bundled source, not a blog):

- Thinking: a decided default (on, low effort, or off) sent through what opencode 2.3 really passes to the server
  (e.g. `chat_template_kwargs`; the GGUF's embedded template has `enable_thinking`, `reasoning_effort`,
  `preserve_thinking`), and `output` sized so reasoning cannot use it all up (a write-up saw opencode end with no
  answer after reasoning filled 8192 tokens); the reasoning field opencode reads matches llama-server's
  `reasoning_content`.
- opencode's request timeout covers a slow cold prompt (minutes on partial offload), set if 2.3 has a setting.
- The model is declared text-only (no image input sent to a server without the projector).
- The fake server speaks llama-server's dialect (streamed `reasoning_content` deltas, tool calls split over chunks,
  `finish_reason: "tool_calls"`), and checks.opencode asserts on the request body (tools, max tokens, thinking
  kwargs).
- The portable copy keeps the provider deny, the reserved shell denies and the integration deny (asserted), and the
  docs list what it loses against the Nix one (path denies outside a project, git identity, Playwright).
- The documented server command has `--parallel 1`, `--jinja`, `--reasoning-format`, `--no-context-shift`,
  `--no-mmproj`, `--alias`, names the llama.cpp build checked, and pins opencode 2.3.0 for install; the NixOS recipe
  uses the flake's pinned nixpkgs and states the CUDA compile.

| Item | What                                                                                                     | Status | Commit  |
| ---- | -------------------------------------------------------------------------------------------------------- | ------ | ------- |
| T1   | Hosted provider removed; local Qwen3.8 server as the provider; portable opencode setup; theory docs, ADR | done   | e4f6e9c |
