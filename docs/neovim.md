# Neovim

`home/flodet/_shared/components/neovim/` (imported by `home/flodet/_shared/global.nix`)
sets up Neovim on every home-manager host. All plugins come from nixpkgs;
nothing is downloaded at runtime (easy-dotnet's server asks nuget.org for
updates, see Limits). The config is `init.lua` next to the module.

## What is in the base

- **LSP:** Neovim's built-in client with the server definitions of
  `nvim-lspconfig`. A server from the list in `init.lua` is enabled as soon as
  its binary is on `PATH`: `nixd`, `lua_ls`, `bashls`,
  `roslyn_ls` (C#), `ts_ls`, `basedpyright`, `ruff`, `clangd`, `gopls`,
  `jsonls`, `yamlls`, `taplo`, `marksman`, `typos_lsp` (spelling, with the
  project's `_typos.toml`). `rust-analyzer` is started by rustaceanvim
  (below), not by nvim-lspconfig's `rust_analyzer`.
- **Code lenses** (Neovim 0.12's `vim.lsp.codelens`, every server that has
  them): a line above functions and tests, e.g. rust-analyzer's `▶ Run`,
  `Debug`, implementations and references; `Space c l` runs the one of the
  line (asks when there are several).
- **Always available** (on nvim's own `PATH`, after the project's):
  `nixd` + `nixfmt`, `lua-language-server`, `bash-language-server` +
  `shellcheck`, and `ripgrep`, `fd`, `fzf`, `wl-clipboard` for the pickers and
  the clipboard. Claude Code's `home.packages` also put `rust-analyzer`,
  `typescript-language-server` and `csharp-ls` on the user `PATH` on
  workstations.
- **Treesitter** with all grammars (highlighting, folds), **gitsigns**,
  **which-key**, `mini.nvim` (statusline, pairs, surround, text objects, file
  explorer, icons; stylix's colors use `mini.base16`), **direnv.vim**.
- **Completion** (`blink.cmp`): the first item shows as ghost text, `Tab`
  takes it (or the item picked with `C-n`/`C-p`/arrows) and jumps to a
  snippet's next field; `Enter` takes only a picked item, else it is a new
  line. Snippets from `friendly-snippets`; signature help; the menu opens by
  itself on the `:` command line (not for `/` searches), where `Tab` /
  `S-Tab` pick and `Left` / `Right` still move the cursor.
- **Diagnostics:** an icon in the gutter, underlined, the first line of the
  message at the end of other lines (warnings and errors only; info and
  hints are in the gutter) and the whole message (with its source, every
  severity) below the cursor line; the cursor line doesn't show it twice. `Space x x`
  puts every diagnostic of the open buffers into the quickfix list (the
  error list; `Enter` jumps, `:cnext`/`:cprev`), `Space f d` is the same as a
  picker.
- **Code actions:** a bulb (`󰌵`) at the end of the cursor line when a
  language server has code actions for it (one request after each pause of
  `updatetime`, only to servers that offer them); `Space c a` lists them.
  **Inlay hints** are on where the server supports them (`Space c h`
  toggles); `lua_ls` gets `hint.enable`.
- **Pickers** (`fzf-lua`, with preview): files, recent files, grep, the word
  under the cursor, buffers, help, keys, commands, diagnostics, workspace
  symbols; with a language server `gd`, `grr`, `gri` and `gO` keep Neovim's
  meaning but open fzf-lua's lists (a single result jumps there).
- **Search and replace** in the project with a preview: `grug-far.nvim`
  (`Space s r`, prefilled with the word or the visual selection; ripgrep).
- **Git changes** (`gitsigns`): `]h`/`[h`, `Space h` stage, reset, preview,
  blame, diff.
- **Git** (`neogit`, with `codediff.nvim` as its diff view): `Space g g`
  opens the status (`s` stage, `u` unstage, `x` discard, `c` commit, `b`
  branch, `l` log, `r` rebase, `Z` stash, `m` merge, `?` every popup);
  `Space g c` / `g l` / `g b` open the commit, log and branch popups
  directly. A commit message is written in a buffer (Insert mode when it is
  empty; with `commit.verbose` the diff is below it): `:wq` commits,
  `Ctrl-c Ctrl-k` aborts. `d` in the status opens the diff popup, `d d` the file under the
  cursor in codediff (side by side, VS Code's diff algorithm, its own
  highlights, not Vim's diff mode; `]c`/`[c` hunks, `]f`/`[f` files, `-`
  stage the file, `Space h s`/`h u`/`h r` the hunk, `g?` its keys, `q`
  closes). `Space g d` opens every change of the work tree and the index in
  it, `Space g h` the history of the file (`:CodeDiff history` the
  repository's). A merge conflict: `s` on the unmerged file in the status
  opens codediff's 3-way view, theirs and ours on top, the result below;
  `Space c o` takes ours, `c t` theirs, `c b` both, `c x` the base (upper
  case: every conflict of the file), `]x`/`[x` the next conflict; `:w` in
  the result window and `q`, and neogit stages the file. Everything is
  local git: no forge, no account. Only what you ask for reaches a remote:
  fetch, pull, push, the tag popup's prune (`git ls-remote --tags`, then a
  push) and codediff's `pr` subcommand; neogit's fetch after a checkout is
  off (its default `fetch_after_checkout = false`). codediff's diff
  library is built by Nix; its file watcher, a binary it would download,
  is off (`CODEDIFF_WATCHER_NO_AUTO_INSTALL`), so an open view refreshes by
  polling git every 500 ms. Inside a codediff tab its keys win: `Space e`
  focuses its file list, `Space b` hides it, `gc` folds unchanged lines.
  Signed commits (`commit.gpgSign`, `components/git/gitconfig`): git asks
  gpg-agent, which shows pinentry-gnome3's dialog and waits for the
  YubiKey's touch outside Neovim; a passphrase or PIN prompt on the
  terminal instead (`Enter passphrase`, `Enter PIN for`) neogit asks for
  in the command line. Without a graphical session (over SSH, on a
  TTY) pinentry-gnome3 falls back to its curses prompt, which neogit's
  pseudo-terminal doesn't show: the commit seems to hang until pinentry
  times out, so commit from a shell there.
- **Where am I:** `dropbar.nvim` breadcrumbs in the winbar and
  `nvim-treesitter-context` (the enclosing function or block stays on top,
  at most 3 lines), both only in file buffers: not on the start sheet, the
  cheat sheet, quickfix or the debug panel.
- **Built in (Neovim 0.12):** `:Undotree` (`nvim.undotree`, `Space u`) and
  `nvim.difftool`: `:DiffTool left right` compares two files or two
  directories (a quickfix list of changed files, each opened as a diff), and
  `nvim -d dir1 dir2` does the same. Floats have rounded borders
  (`winborder`).
- **Debugging:** `nvim-dap` with `nvim-dap-view` (the panel: scopes,
  watches, breakpoints, threads, exceptions, REPL; values inline in the code).
  `F5` in a Rust or C# file builds the project (`cargo build` or
  `cargo test --no-run`, `dotnet build`), picks the program it built (asks when there are
  several) and starts it under `lldb-dap` or `netcoredbg`. A failed build or a
  missing tool is reported, nothing starts. The debugger comes from the
  project's dev shell like its language server: `lldb` (Rust) or `netcoredbg`
  (C#). `.vscode/launch.json` entries are offered too, except those that need
  VS Code (`preLaunchTask`, `pipeTransport`, e.g. from `winvm vscode setup`). The panel opens with the session and stays
  after it on the REPL tab, which has the program's output; `Space d v` hides
  it. No terminal for the program, so it can't read input (lldb stops on each
  `SIGWINCH` of one).
- **Rust** (`rustaceanvim`): rust-analyzer with the client commands its
  lenses need. `Run` opens a terminal split (`Esc` closes it), `Debug` builds
  and starts the target under `lldb-dap` like `F5`; a test lens runs through
  neotest. `Space r` (in Rust files): runnables, testables, debuggables (pick
  a target), expand a macro, explain an error (`rustc --explain`), an error
  as cargo prints it, open `Cargo.toml`, the parent module; `:RustLsp` has
  more. rustaceanvim adds no entries to `F5`'s list (its
  `autoload_configurations` would `cargo build` every target for that) and
  uses `lldb-dap`, never codelldb or mason, without a terminal for the
  program (as `F5`).
- **Cargo.toml** (`crates.nvim`): the newest version of each dependency at
  the end of its line, fetched from crates.io; completion of names, versions
  and features (its in-process language server, so blink.cmp's LSP source
  lists them), `K` for the crate's details, code actions, `Space r u` /
  `Space r U` update the crate within its version range or to the newest
  version, `Space r v` lists its versions. Offline every dependency stays
  at `Loading`, without errors.
- **Tests** (`neotest`): run the nearest test, the file's or all, debug the
  nearest (nvim-dap), a summary of all tests with their results, a test's
  output, the output panel, stop. Results show as signs and failures as
  diagnostics. One adapter per language in `init.lua`; Rust's comes from
  rustaceanvim (rust-analyzer finds the tests, cargo runs them), C#'s from
  easy-dotnet (below).
- **C#** (`easy-dotnet.nvim`): a test runner and the `dotnet` commands of a
  solution through its server, EasyDotnet, which nix-config packages
  (`pkgs/easydotnet`, on Neovim's `PATH`): nothing runs
  `dotnet tool install`. It brings about 341 MiB onto every workstation (its
  own .NET 10 runtime and ICU, for when no project `dotnet` is on `PATH`). Nix patches out the plugin's self-install (at
  startup and in `:Dotnet _server update`, which says where the server comes
  from instead) and the server's "update available" notice that points
  there. The server runs on the project's `dotnet` (its dev shell's SDK
  builds and runs the tests), so it starts at first use, after direnv loaded
  the shell. `Space n t` (in C# and project files) opens the runner: the
  first time it asks for the solution when there are several and remembers
  it per directory; `r` runs the test, class or project under the cursor,
  `R` all, `d` debugs (with the netcoredbg EasyDotnet brings), `p` the
  stack trace, `gf` the file, `e` the build
  errors, `o` expands and `q` closes it. neotest's `Space t r` / `t f` /
  `t d` run C# tests too once the solution is chosen. `Space n r` runs a
  project, `n a` adds a NuGet package, `n s` the user secrets, `n n` every
  `:Dotnet` command (build, restore, new, EF, outdated packages, ...).
  roslyn_ls stays the C# language server: easy-dotnet's own Roslyn client
  (which would download roslyn-language-server) and its `.csproj` language
  server are off, and so is its filling of a new, empty `.cs` file with a
  namespace and a class. Its own keys stay: `Space a r` in a `.csproj`
  adds a project reference, `Space p u` / `p a` in `:Dotnet outdated`
  upgrade a package / all.
- **Build, check, terminal** (own Lua on Neovim's built-ins, no plugin:
  `overseer.nvim` and `toggleterm.nvim` are unmaintained by G-15's rule).
  `Space m b` builds the project in the background (`vim.system`) and puts
  the output, parsed with an errorformat, into the quickfix list: it opens
  (the cursor stays in the code) when the build fails and closes when it
  succeeds; a notification says that it started and how it ended, with the
  duration. A failed build without an error at a file position (dotnet's
  restore, MSBuild, a missing tool) puts its output as it is into the list. `Space m b` during a build stops it and starts again, `Space m s`
  stops it (the whole process group: `sh`, cargo, rustc); quitting Neovim
  stops it too. `Space m c` runs the project's check in a terminal split at
  the bottom (tests and linters print long, coloured output in their own
  formats, which an errorformat would mangle), the cursor stays in the code,
  a notification gives the result (`Space m s` stops it: "Check stopped");
  running it again replaces the split. The command comes from `.nvim.lua`
  (below), else from the nearest marker above the file, in one directory
  the first of: `Cargo.toml` (`cargo build` / `cargo test` in the
  workspace root `cargo locate-project --workspace` names, else the
  `Cargo.toml`'s directory, with the errorformat of `:compiler cargo` and
  `CARGO_TERM_COLOR=never`), `*.sln` / `*.slnx` / `*.csproj`
  (`dotnet build -nologo -tl:off -consoleloggerparameters:NoSummary` with
  `:compiler dotnet` / `dotnet test`), `Makefile` (`make` / `make check`),
  `flake.nix` (`nix build` / `nix flake check`; after the Makefile, as a
  flake next to one is often only its dev shell); without a compiler the
  global `errorformat`. Paths in the output count from the directory the command
  ran in. `Space m t` or `Ctrl-/` (also inside it) shows or hides one
  terminal for all tabs (a bottom split, 30 % of the height, in Terminal
  mode); its shell keeps running while it is hidden and starts in the
  project (the nearest `.git` or `flake.nix`) with Neovim's environment,
  so direnv's dev shell is in it. `Esc` stays the shell's (vi mode,
  programs); `Ctrl-\ Ctrl-n` goes to Normal mode (`i` types again). As the
  last window of a tab it gives its place to the buffer used last. After
  its shell exited the next toggle starts a new one.
- **Formatting** (`conform.nvim`): in a project with `treefmt.toml` (or
  `.treefmt.toml`) and `treefmt` on `PATH`, a saved file has the bytes
  `nix fmt` gives it, and format on save is on
  (`vim.g.format_on_save = false` in `.nvim.lua` turns it off). Without treefmt the language server
  formats, on save only with `vim.g.format_on_save = true`. `Space c f`
  formats the file or the selection either way. A file treefmt excludes or
  no formatter matches stays as it is, as with `nix fmt`: no language server,
  no error (even with `on-unmatched = "fatal"`). Neovim asks treefmt about
  the real path when the file opens (`treefmt --stdin <path>`, which runs the
  formatter on empty input), once per file and `treefmt.toml` version. A
  `treefmt.toml` without the binary gives one notice: add `treefmt` to the
  dev shell. treefmt formats a copy of the buffer next to the file,
  `.conform.<n>.<name>`, so it sees the project's config (`.editorconfig`,
  `dotnet format --folder`), git or not; the copy is gone when the save ends,
  also after a timeout and `:wq` (treefmt runs under `timeout`, whose process
  group is stopped with it, and Neovim removes its own copies at exit). Two
  exceptions:
  - **Rust** goes to rust-analyzer, else to rustfmt on the buffer (stdin,
    the edition from `Cargo.toml`), not to treefmt: rustfmt on the copy
    follows `mod x;`, fails for a file whose child modules sit in its own
    directory (`src/m.rs` with `src/m/inner.rs`) and rewrites the child
    module files on disk. rustfmt's settings belong in `rustfmt.toml` or
    `Cargo.toml`, not in options in `treefmt.toml` (keep the edition there
    the same as in `Cargo.toml`).
  - Includes that name a whole file (`{,**/}.envrc`, `.gitignore`,
    `Makefile`) don't match the copy's name: those files are left alone on
    save (`nix fmt` still formats them).

  Format on save waits up to 5 s (`dotnet format` alone takes over 1 s), then
  saves the file as it is.

- **Lint inline:** `typos-lsp` (spelling) and `markdownlint-cli2` for
  Markdown (`nvim-lint`, on opening, saving and leaving Insert mode), each
  only when the project's dev shell has it. markdownlint reads the buffer and
  runs in the directory of the nearest `.markdownlint-cli2.{jsonc,yaml,cjs}`
  or `.markdownlint.{json,jsonc,yaml}` (a nested project has its own), else
  the git root, so it uses that config; `--no-globs` keeps it from linting the
  files the config's `globs` list as well.
- `.editorconfig` is honored by Neovim itself.
- Grammars come from Nix: `:TSInstall` is not used, and
  `:checkhealth nvim-treesitter` errors about `tree-sitter-cli` and a non-writable install
  directory are expected.

**Cheat sheets** (`home/flodet/_shared/components/neovim/`): Neovim started
without a file shows `start.txt` instead of its intro, the first steps
(write, save, quit, undo, open a file, search, help) in 21 lines of at most
52 columns, so it fits an 80×24 terminal. It is drawn into the empty buffer
(virtual lines; the buffer stays empty) until you type or open a file.
`Space ?` or `:Cheatsheet` opens `cheatsheet.txt`, the longer page (modes,
files, moving, search, editing, code, git, debugging, tests, Rust, build and
terminal, windows); `q` goes back. Their format: `# ` a
heading, two spaces and a key in 13 columns then its meaning, other lines
plain. The flake check `neovim` drives both in tmux. Longer lessons:
`:Tutor`, `:help`.

Keys (leader is Space; `which-key` shows the rest):

| Key                                                                | Action                                                                                                               |
| ------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------- |
| `<leader>ff` / `fo` / `fg` / `fw` / `fb` / `fh` / `fr`             | files, recent files, grep, grep the word, buffers, help, resume picker                                               |
| `<leader>fk` / `fc` / `fd` / `fs`                                  | keys, commands, workspace diagnostics, workspace symbols                                                             |
| `<leader>sr` (normal, visual)                                      | search and replace in the project (grug-far)                                                                         |
| `<leader>fe`                                                       | file explorer (`mini.files`): `l` open, `h` up, `q` close, edit names and `=` applies, `g?` help                     |
| `<leader>?`                                                        | the cheat sheet                                                                                                      |
| `gd` / `gD`                                                        | definition (fzf-lua), declaration                                                                                    |
| `grr`, `gri`, `gO`                                                 | references, implementations, symbols of the file (fzf-lua lists)                                                     |
| `K`, `grn`, `gra`                                                  | Neovim defaults: hover, rename, code action                                                                          |
| `<leader>ca` (normal, visual)                                      | code actions                                                                                                         |
| `[d` / `]d`, `<leader>e`, `<leader>xx`                             | previous/next diagnostic, line diagnostics, all diagnostics in the quickfix list                                     |
| `<leader>cf`, `<leader>ch`, `<leader>cl`                           | format, toggle inlay hints, run the code lens of the line                                                            |
| `Tab` / `S-Tab`, `Enter`, `<C-space>`, `<C-n>`/`<C-p>`, `<C-e>`    | completion: take the first or picked item / next snippet field, previous; take a picked item; open; move; close      |
| `]h` / `[h`, `<leader>hs` / `hr` / `hp` / `hb` / `hd`              | next/previous git change; stage, reset (also on a visual selection), preview, blame the line, diff against the index |
| `<leader>gg`, `<leader>gc` / `gl` / `gb`                           | git status (neogit); its commit, log, branch popups                                                                  |
| `<leader>gd`, `<leader>gh`                                         | every change of the work tree and the index (codediff), the history of the file                                      |
| `<leader>co` / `ct` / `cb` / `cx` (codediff's conflict view)       | take ours, theirs, both, the base (upper case: every conflict of the file); `]x` / `[x` next/previous conflict       |
| `<leader>u`                                                        | undo tree                                                                                                            |
| `F5` / `<leader>dc`, `S-F5` / `<leader>dq`                         | debug: build and start or continue, stop                                                                             |
| `F9` / `<leader>db`, `<leader>dB`                                  | breakpoint, breakpoint with a condition                                                                              |
| `F10` / `<leader>dn`, `F11` / `<leader>di`, `S-F11` / `<leader>do` | step over, into, out                                                                                                 |
| `<leader>dr`, `<leader>dl`, `<leader>dw`, `<leader>dv`             | run to the cursor, run the last again, watch the word, panel                                                         |
| `<leader>tr` / `tf` / `ta`, `<leader>td`, `<leader>tq`             | tests: run the nearest, the file's, all; debug the nearest; stop                                                     |
| `<leader>ts` / `to` / `tp`                                         | tests: summary, output of the nearest, output panel                                                                  |
| `<leader>nt` / `nr` / `na` / `ns` / `nn` (C#)                      | test runner, run a project, add a NuGet package, user secrets, every `:Dotnet` command                               |
| `<leader>rr` / `rt` / `rd` (Rust)                                  | runnables, testables (neotest), debuggables                                                                          |
| `<leader>rm` / `re` / `rx` / `rc` / `rp` (Rust)                    | expand macro, explain error, the error as cargo prints it, open `Cargo.toml`, parent module                          |
| `<leader>ru` / `rU` / `rv` (`Cargo.toml`)                          | update the crate, upgrade it, its versions                                                                           |
| `<leader>mb` / `mc` / `ms`                                         | build into the quickfix list, check in a terminal, stop the build and the check                                      |
| `<leader>mt`, `<C-/>` (also in the terminal)                       | show / hide the terminal                                                                                             |

Plugins added for G-15 and why they count as maintained (in the locked
nixpkgs, not archived, a commit since 2026-05-29; the date is that of the
locked version):

| Plugin                         | Locked version                                                | Commit date |
| ------------------------------ | ------------------------------------------------------------- | ----------- |
| `friendly-snippets`            | 0-unstable-2026-11-08                                         | 2026-11-08  |
| `grug-far.nvim`                | 1.6.78 (luarocks, commit `11595bf`)                           | 2026-08-13  |
| `dropbar.nvim`                 | 14.2.1-unstable-2026-11-15                                    | 2026-11-15  |
| `nvim-treesitter-context`      | 1.0.0-unstable-2026-10-09                                     | 2026-10-09  |
| `conform.nvim`                 | 9.1.0-unstable-2026-08-11 (commit `016802d`)                  | 2026-08-11  |
| `nvim-lint`                    | 05-unstable-2026-10-29 (commit `52107ce`, Codeberg)           | 2026-10-29  |
| `rustaceanvim`                 | 9.2.2 (tag `v9.2.2`; upstream's last commit 2026-11-27)       | 2026-10-26  |
| `crates.nvim`                  | 0.7.1-unstable-2026-09-12 (commit `7039bc1`, upstream's last) | 2026-09-12  |
| `neotest`                      | 5.20.0 (commit `1c529a1`; upstream's last commit 2026-08-16)  | 2026-07-24  |
| `nvim-nio` (neotest's library) | 1.10.1 (commit `21f5324`; upstream's last commit 2026-07-15)  | 2025-01-20  |
| `neogit`                       | 3.0.0-unstable-2026-11-17 (upstream's last commit 2026-11-24) | 2026-11-17  |
| `codediff.nvim`                | 4.0.6 (tag `v4.0.6`, upstream's last commit)                  | 2026-11-13  |
| `easy-dotnet.nvim`             | 0-unstable-2026-11-09 (commit `b44a867`, upstream's last)     | 2026-11-09  |

Not used, though common: `trouble.nvim` (last commit 2025-10), `snacks.nvim`,
`overseer.nvim` (2026-05), `toggleterm.nvim` (2025-03), `diffview.nvim`
(2024); see G-15's assumptions in `docs/goals.md`.

## Projects extend it

Every project brings its own tools through its flake and direnv
(`.envrc`: `use flake`):

1. **Server and formatter in the dev shell.** Add the language server to the
   flake's `devShells.default` packages, e.g. `roslyn-ls` and `dotnet-sdk_10`,
   `rust-analyzer` and `cargo`, `basedpyright` and `ruff`. With a server from
   the list above that is all: Neovim started in the project (or `:cd` into
   it, direnv.vim loads the environment) enables it, and the project's version
   wins over a global one. For formatting and lint the dev shell adds
   `treefmt` with the formatters its `treefmt.toml` names (the flake's
   `formatter` runs the same, so `nix fmt` and saving agree), `typos-lsp`
   (with `_typos.toml`) and `markdownlint-cli2` (with
   `.markdownlint-cli2.jsonc`).
2. **Settings, other servers, format on save: `.nvim.lua`** in the project
   root, committed. Neovim runs it (`'exrc'`, also from parent directories)
   only after you trust it, and asks again after every change, so read it
   first: it is code. At the prompt press `v`, read it in the window that
   opens, then `:trust` there. `:trust` in another buffer (the empty start
   buffer, a file tree) fails with "Cannot update trust file: buffer is not
   associated with a file". Example:

   ```lua
   vim.lsp.config('rust-analyzer', {   -- rustaceanvim's name; 'rust_analyzer' works too
     settings = { ['rust-analyzer'] = { check = { command = 'clippy' } } },
   })
   vim.lsp.enable('csharp_ls')    -- a server outside the default list
   vim.g.format_on_save = true    -- LSP format on save; with treefmt.toml on by default, false turns it off
   vim.g.build_cmd = 'cargo build --workspace --all-targets'  -- Space m b (a shell command, in the project root)
   vim.g.build_efm = '%f:%l:%c: %m'   -- its errorformat (:help errorformat), else the detected compiler's
   vim.g.check_cmd = 'nix flake check' -- Space m c, in a terminal
   require('lint').linters_by_ft.yaml = { 'yamllint' }   -- more linters (nvim-lint's names)
   ```

   With `treefmt.toml`, a project's own format-on-save code in `.nvim.lua`
   is redundant: treefmt formats every file as `nix fmt` does, ahead of any
   language server. That covers the project templates' workarounds (`lua_ls`'s
   formatter switched off, the `stylua` language server with treefmt's flags,
   the LaTeX template's `BufWritePre` autocmd that runs `tex-fmt`, together
   with its `vim.g.format_on_save = true`).

   rust-analyzer's settings: `vim.lsp.config('rust-analyzer', ...)`, or
   nvim-lspconfig's name `rust_analyzer` as the templates' `.nvim.lua` have
   it: rustaceanvim reads only the first, the base merges the second's
   settings in (with nvim-lspconfig's own: every lens on), the first wins.
   Without a `check` setting rustaceanvim runs `cargo clippy --no-deps` when
   `cargo-clippy` is on `PATH`. `vim.g.rustaceanvim` in `.nvim.lua` doesn't
   take effect: the base reads it at startup (neotest's adapter loads it).

   More debug configurations: `.vscode/launch.json` (nvim-dap reads it), or
   `require('dap').configurations.rust` / `.cs` in `.nvim.lua`. For `F5` the
   dev shell adds `lldb` (Rust) or `netcoredbg` (C#).

   A Rust project's dev shell: `rust-analyzer`, `cargo`, `rustc`, `lldb`
   (debugging), `clippy` (rust-analyzer's check) and
   `RUST_SRC_PATH = "${pkgs.rustPlatform.rustLibSrc}"` (the standard
   library's sources for rust-analyzer), as the rust template has it.
   `cargo-nextest` is optional: on `PATH`, rustaceanvim and neotest run the
   tests with it instead of `cargo test`.

   Larger configs can live in `.nvim/lsp/<name>.lua` with
   `vim.opt.runtimepath:append('.nvim')` in `.nvim.lua` (`:help 'exrc'`).

   The commands run with `sh -c` in the directory of the marker found
   (`Cargo.toml`, ...), else the working directory; `vim.b.build_cmd` and
   the other `vim.b.*` win over `vim.g.*`, e.g. for one file type in a
   `FileType` autocmd. A build's file paths count from that directory.
   Every build's end, a stopped one's too, fires `User BuildFinished`.

3. **Plugins: a pack from the dev shell** ([ADR 0010](adr/0010-language-tooling-in-projects.md)).
   The dev shell exports `NVIM_PROJECT_PACKS`, a colon-separated list of
   directories laid out as Vim packages (`pack/<name>/start/<plugin>`,
   `pack/<name>/opt/<plugin>`); nixpkgs' `vimUtils.packDir` builds one from
   `vimPlugins`. Neovim appends each directory to `packpath` once you trust
   it: the same prompt as for `.nvim.lua`, where `a` (allow) trusts it, or
   `:trust <dir>`. A directory is trusted by its resolved path, not its
   content: a store path gets a new name, and so a new prompt, when its
   content changes, while a writable directory stays trusted whatever is put
   into it later (keep packs in the store). A directory you ignore at the
   prompt stays skipped until Neovim restarts, also after `:trust <dir>`.
   An entry that isn't a directory, or whose path has one of
   `, [ ] * ? { } \` (`packpath` splits at commas, globs read the rest), is
   skipped with a warning. Started inside
   the dev shell, the packs are there before the project's `.nvim.lua` runs:
   it can `require` the start plugins' modules (their `plugin/` files run
   after it, as for every start plugin) and `vim.cmd.packadd` the opt ones.
   When direnv.vim loads the project after startup (`User DirenvLoaded`),
   the packs come then and only their start plugins' `plugin/` files are
   sourced: not `after/plugin/` or `ftdetect/`, and `FileType` already fired
   for open buffers, and `.nvim.lua` ran at startup only, so quit and start
   Neovim in the project for the full effect. The project's `.nvim.lua` sets the plugins up with their
   own and Neovim's APIs, nothing from the base:

   - language servers and their markers: `vim.lsp.config(name, { ... })`
     with `cmd`, `filetypes` and `root_markers`, then `vim.lsp.enable(name)`
     (a server outside the base's list, or one the pack's plugin starts
     itself);
   - build and check: `vim.g.build_cmd`, `vim.g.build_efm`,
     `vim.g.check_cmd` (above);
   - debugging: `require('dap').adapters.<name>` and
     `require('dap').configurations.<filetype>` (or `.vscode/launch.json`);
   - tests: neotest's `require('neotest').setup_project(root, config)`,
     with `config.adapters` from the pack (example below);
   - keys: `vim.keymap.set` (with `buffer = true` in a `FileType`
     autocmd for one language).

   Worked example, a project's `flake.nix` and `.nvim.lua`:

   ```nix
   devShells.default = pkgs.mkShell {
     packages = [ pkgs.some-language-server ];
     env.NVIM_PROJECT_PACKS = "${pkgs.vimUtils.packDir {
       project = {
         start = [ pkgs.vimPlugins.some-plugin ];   # loaded by itself
         # packadd'ed by .nvim.lua; neotest and its libraries come from the base
         opt = [ (pkgs.vimPlugins.neotest-some.overrideAttrs { dependencies = [ ]; }) ];
       };
     }}";
   };
   ```

   ```lua
   vim.g.build_cmd = 'make'
   -- no pack when Neovim started outside the dev shell or its directory isn't trusted
   local ok, plugin = pcall(require, 'some-plugin')
   if ok then
     plugin.setup({})
     vim.cmd.packadd('neotest-some')
     require('neotest').setup_project(vim.fn.getcwd(), { adapters = { require('neotest-some') } })
   end
   ```

   Without the `pcall` the `require` fails with an error at startup whenever
   the pack is missing; the rest of the file then doesn't run.

   `packDir` puts the dependencies of every plugin, the opt ones' too, into
   `start`. A dependency the base already has (`neotest`, `nvim-nio`,
   `plenary.nvim`, ...) would then be there twice: `require` finds the
   base's copy, but both copies' `plugin/` files run. So a pack lists only
   plugins the base lacks and drops the dependencies the base has:
   `(pkgs.vimPlugins.neotest-some.overrideAttrs { dependencies = [ ]; })`
   (a dependency the base lacks stays listed in `start` or `opt`).

   The flake check `neovim-packs` (`packs-test.sh`) proves it with a dummy
   pack: loaded only with the variable and a trusted directory, required
   from a trusted `.nvim.lua`, an opt plugin added by it, start plugins
   sourced once, also when direnv loads after startup, the resolved path on
   `packpath`, a warning for a missing directory or one with a comma or glob
   characters, and an untrusted `.nvim.lua` doesn't run.

This repository's own `.nvim.lua` points `nixd` at the flake for NixOS and
home-manager option completion, turns on format on save and makes
`Space m b` evaluate every output (`nix flake check --no-build`: the flake
has no default package for `nix build`; `at file:line:col:` in nix's output
jumps) and `Space m c` run `nix run .#check`.

## Limits

- A server that already started with a global binary keeps running after
  direnv switches `PATH`; `:lsp restart` (or reopening Neovim in the project)
  picks up the project's version.
- Neovim 0.12.6 may draw `lua_ls`'s inlay hints only after the first edit
  of the buffer (upstream; they are enabled from the start).
- nixpkgs' `netcoredbg` 3.1.3 debugs .NET 10 but crashes (SIGSEGV) on .NET
  11: no C# debugging for .NET 11 projects until a newer version lands.
- easy-dotnet: neotest's `Space t a` (all tests) in a solution whose
  directory has no project of its own fails (`Node <dir> not found`) and
  leaves C# runs through neotest waiting until Neovim restarts (upstream);
  `R` in the runner (`Space n t`) runs them all. The server asks nuget.org
  whether a newer EasyDotnet exists (no option turns that off); its answer
  is not shown. A server started outside the dev shell runs on the .NET 10
  runtime from Nix and finds no SDK (`Failed to initialize server`):
  `:Dotnet _server restart` after direnv loaded it. A `dotnet` on `PATH`
  that is a wrapper script rather than a symlink into an SDK's
  `share/dotnet` (nixpkgs' SDK is fine) makes the server's wrapper set a
  wrong `DOTNET_ROOT`: it exits with 131 (`.NET location: Not found`).
- A project's packs stay loaded after you leave it (`:cd`, direnv
  unloads): plugins cannot be unloaded; restart Neovim.
- `.nvim.lua` and `.envrc` are code that runs in your editor and shell, outside
  any agent sandbox. Review changes an agent made to them before `:trust` or
  `direnv allow`.
