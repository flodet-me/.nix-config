# 0010: Language tooling lives in the projects; nix-config offers extension points

Date: 2026-11-30. Status: accepted; extension points implemented (G-20 P1),
the language packs moved to the templates repo in P2 and leave nix-config in
P3 (Claude Code: P3b). Decided by: agent.

## Context

Goal G-20 (docs/goals.md): "I still do not want to have project repo stuff in
this config, like dotnet or rust. Just to enable it in the repos. Should be
extensible right?" Until now the Neovim, Claude Code and opencode components
carried each language's plugins, settings, keys, tests and even a packaged
server (`pkgs/easydotnet`), so every workstation paid for every language and
nix-config changed whenever a project's stack did. Projects already bring
their language servers, formatters and debuggers through their flake dev
shell and direnv; what they could not bring was editor plugins.

## Options

1. **A shared flake input of language packs** (one repo, e.g. the templates
   repo, that every project and nix-config import): one copy of each pack,
   but every project depends on another repository at evaluation time, a
   jail would need that repository too, and an update of the shared pack
   changes every project at once.
2. **Packs vendored into each project** by its template (the project's flake
   builds its own pack with `vimUtils.packDir` from nixpkgs plugins): the
   project owns its copy, works alone and in a jail, and changes only through
   its own commits; the price is one copy per project.
3. **Extension points only** in nix-config, language-neutral, whatever a
   project brings: a pack directory on an environment variable for Neovim,
   project settings for Claude Code's plugins, the project's own config for
   opencode.

Options 1 and 2 both need option 3; the question is only where packs come
from.

## Decision

nix-config offers extension points only (3) and names no language in them;
the templates vendor their packs into each project (2), as the goal's
assumption says.

- **Neovim:** a dev shell exports `NVIM_PROJECT_PACKS`, a colon-separated list
  of directories laid out as Vim packages (`pack/*/start/*`, `pack/*/opt/*`).
  `init.lua` appends each to `packpath` before the project's `.nvim.lua`
  runs (startup inside the direnv environment) or when direnv.vim loads the
  project later (`User DirenvLoaded`, where it also sources the start
  plugins' `plugin/` files, which Neovim does only at startup). Each
  directory must pass `vim.secure.read` first: the same trust prompt and
  database as `.nvim.lua` (directories are trusted by resolved path; a Nix
  store path changes it with its content). The project's trusted `.nvim.lua` sets
  the plugins up with Neovim's and the plugins' own APIs (`vim.lsp.config` /
  `vim.lsp.enable` with `root_markers`, `vim.g.build_cmd` / `check_cmd` /
  `build_efm`, `require('dap').adapters` / `.configurations`,
  `require('neotest').setup_project`): no new API in the base.
- **Claude Code:** a project turns a language-server plugin on in its
  `.claude/settings.json` (`enabledPlugins`); project settings win over the
  user's. The server binary comes from the dev shell's `PATH`.
- **opencode:** reads the project's `opencode.json` / `.opencode/` itself;
  global policies still win. opencode 2.3 has no language-server runtime yet,
  so a project can only add formatters there.
- A flake check (`neovim-packs`) proves the Neovim mechanism with a dummy pack
  from a fake dev shell environment.

## Consequences

- A project gets its plugins only through its dev shell: started outside it
  (no direnv), Neovim has the base alone. `.nvim.lua` runs once, at startup
  (Neovim's exrc): a pack that arrives later (`:cd` into a project, direnv
  loaded after startup) is on `packpath` with its start plugins loaded, but
  the project's setup needs Neovim restarted in the project.
- Plugins cannot be unloaded: after leaving a project its packs stay until
  Neovim restarts.
- The real trust boundary is `direnv allow`: the project's `.envrc` and
  shell hook already run code, and direnv.vim sources the environment's
  `DIRENV_EXTRA_VIMRC` unchecked. The pack prompt is a second layer, against
  a variable inherited from another shell and against a store path that
  changed: a pack is trusted like a `.nvim.lua` (prompt, `:trust`), once per
  resolved path, not per content, so every rebuild of a pack asks again,
  while a writable directory stays trusted whatever is put into it later.
  A path with `,` or glob characters is skipped with a warning (`packpath`
  and the `plugin/` glob would read it as something else).
- `vimUtils.packDir` puts the dependencies of opt plugins into `start` too;
  a dependency the base already has would load twice (both `plugin/` files
  run), so packs drop those dependencies
  (`overrideAttrs { dependencies = [ ]; }`) and list only what the base
  lacks (docs/neovim.md).
- A project-enabled Claude Code plugin must be installed on the machine; if
  it is not, Claude Code reports it and names
  `claude plugin install <plugin> --scope project`. So nix-config keeps the
  language-server plugins installed but off (`optInPlugins`, like
  `impeccable`; P3b): their names are the one language mention G-20 allows
  in nix-config, the servers come from the projects' dev shells. The
  alternative, each project installing its own with `--scope project`, is a
  step outside the project's files for every clone.
- Base features that knew languages (the Cargo and .NET build markers,
  F5's builds and debug adapters, the neotest adapters, rustaceanvim,
  crates.nvim, easy-dotnet.nvim and `pkgs/easydotnet`) moved to the packs
  in P3a. The base's server list (enabled when the binary is on `PATH`) keeps
  only the servers for nix-config's and every project's files (Nix, Lua,
  shell, JSON, YAML, TOML, Markdown, spelling); a project enables its
  language's server in `.nvim.lua`. The hooks the packs use are tested
  with language-free fakes (flake check `neovim`), not with a toolchain.
