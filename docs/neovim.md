# Neovim

Neovim set up as an IDE on every home-manager host: language servers,
completion, git, debugging, tests, build and format on save. All plugins come
from nixpkgs; nothing is downloaded at runtime. It names no programming
language: each project brings its language server, debugger and test adapter
through its dev shell and a trusted `.nvim.lua` ("Projects extend it" below).

## Common tasks

- **First steps:** `nvim` without a file shows a short start sheet. `Space ?`
  opens the full cheat sheet, `:Tutor` a 30-minute lesson. Press `Space` and
  wait: `which-key` lists what follows.
- **Set up a project:** add its language server to the flake's dev shell and
  write a `.nvim.lua` with `vim.lsp.enable('<name>')`. Start `nvim` in the
  project. At the prompt `exrc: Found untrusted code.` press `v`, read the
  file, then type `:trust` in that window. Details: "Projects extend it".
- **Find:** `Space f f` files, `Space f g` grep, `Space s r` search and
  replace in the project.
- **Code:** `gd` definition, `grr` references, `K` hover, `grn` rename,
  `Space c a` code actions, `Space c f` format (on save too in a project
  with `treefmt.toml`).
- **Git:** `Space g g` opens the status: `s` stage, `c` commit, `?` every
  popup.
- **Build, check, terminal:** `Space m b` builds (errors in the quickfix
  list), `Space m c` runs the check in a terminal, `Space m t` or `Ctrl-/`
  shows or hides a terminal.
- **Debug and test:** `F9` breakpoint, `F5` start; `Space t r` runs the
  nearest test (once the project has set them up).

## Keys

Leader is Space; `which-key` shows the rest.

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
| `F5` / `<leader>dc`, `S-F5` / `<leader>dq`                         | debug: start (the project's configurations) or continue, stop                                                        |
| `F9` / `<leader>db`, `<leader>dB`                                  | breakpoint, breakpoint with a condition                                                                              |
| `F10` / `<leader>dn`, `F11` / `<leader>di`, `S-F11` / `<leader>do` | step over, into, out                                                                                                 |
| `<leader>dr`, `<leader>dl`, `<leader>dw`, `<leader>dv`             | run to the cursor, run the last again, watch the word, panel                                                         |
| `<leader>tr` / `tf` / `ta`, `<leader>td`, `<leader>tq`             | tests: run the nearest, the file's, all; debug the nearest; stop                                                     |
| `<leader>ts` / `to` / `tp`                                         | tests: summary, output of the nearest, output panel                                                                  |
| `<leader>mb` / `mc` / `ms`                                         | build into the quickfix list, check in a terminal, stop the build and the check                                      |
| `<leader>mt`, `<C-/>` (also in the terminal)                       | show / hide the terminal                                                                                             |

## If something goes wrong

| You see                                                                                            | Probable cause                                                | What to do                                            |
| -------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- | ----------------------------------------------------- |
| ``exrc: Found untrusted code. To enable it, choose (v)iew then run `:trust`:``                     | the project's `.nvim.lua` is new or changed                   | `v`, read it, `:trust` in the window that opens       |
| `E5570: Cannot update trust file: buffer is not associated with a file`                            | `:trust` typed in another buffer (start buffer, file tree)    | `:trust` in the window `v` opened                     |
| `exrc: Found untrusted code. DIRECTORY trust is decided only by name, not contents:`               | a pack directory of the dev shell (`NVIM_PROJECT_PACKS`)      | `a` (allow) if you trust it, or `:trust <dir>`        |
| `NVIM_PROJECT_PACKS: <entry> is not a directory, skipped`                                          | the dev shell names a path that does not exist                | fix `NVIM_PROJECT_PACKS` in the project's flake       |
| `NVIM_PROJECT_PACKS: <dir> has one of , [ ] * ? { } \ in its path, skipped`                        | `packpath` splits at commas, globs read the rest              | a path without them (store paths have none)           |
| An error from `require` in `.nvim.lua` at startup                                                  | the pack is missing (outside the dev shell, or not trusted)   | `pcall` ("Plugins from the project")                  |
| `<root> has a treefmt.toml, but treefmt is not on PATH: add treefmt to the dev shell`              | the dev shell lacks `treefmt`                                 | add it to the dev shell                               |
| `Nothing formats this file` (`Space c f`)                                                          | treefmt skips the file; without treefmt: no server formats it | nothing, or add a formatter                           |
| `Nothing to build here: set vim.g.build_cmd in .nvim.lua`                                          | no `Makefile` or `flake.nix` above the file                   | set `vim.g.build_cmd` in `.nvim.lua`                  |
| `No check here: set vim.g.check_cmd in .nvim.lua`                                                  | the same for `Space m c`                                      | set `vim.g.check_cmd`                                 |
| No language server, or the global version of it                                                    | not on `PATH`, not enabled, or started before direnv          | dev shell, `vim.lsp.enable('<name>')`; `:lsp restart` |
| A commit from neogit seems to hang until pinentry times out (over SSH, on a TTY)                   | pinentry's terminal prompt, which neogit doesn't show         | commit from a shell there                             |
| `:checkhealth nvim-treesitter` errors about `tree-sitter-cli` and a non-writable install directory | grammars come from Nix                                        | nothing: expected                                     |

## What is in the base

`home/flodet/_shared/components/neovim/` (imported by
`home/flodet/_shared/global.nix`) sets up Neovim on every home-manager host.
The config is `init.lua` next to the module. It names no programming
language's plugins, debuggers or test adapters: a project brings those
itself ([ADR 0010](adr/0010-language-tooling-in-projects.md)); the templates
in `~/Projects/templates` (`rust`, `dotnet`, `web`) carry language packs to
copy.

### Language servers, completion, diagnostics

- **LSP:** Neovim's built-in client with the server definitions of
  `nvim-lspconfig`. A server from the list in `init.lua` is enabled as soon as
  its binary is on `PATH`: the ones for nix-config's own files and every
  project's (`nixd`, `lua_ls`, `bashls`, `jsonls`, `yamlls`, `taplo`,
  `marksman`, `typos_lsp` for spelling with the project's `_typos.toml`).
  A project enables its language's server in its `.nvim.lua`:
  `vim.lsp.enable('<name>')` (below).
- **Always available** (on nvim's own `PATH`, after the project's):
  `nixd` + `nixfmt`, `lua-language-server`, `bash-language-server` +
  `shellcheck`, and `ripgrep`, `fd`, `fzf`, `wl-clipboard` for the pickers and
  the clipboard.
- **Code lenses** (Neovim 0.12's `vim.lsp.codelens`, every server that has
  them): a line above functions and tests, e.g. `▶ Run`, `Debug`,
  implementations and references; `Space c l` runs the one of the
  line (asks when there are several).
- **Completion** (`blink.cmp`): the first item shows as ghost text, `Tab`
  takes it (or the item picked with `C-n`/`C-p`/arrows) and jumps to a
  snippet's next field; `Enter` takes only a picked item, else it is a new
  line. Snippets from `friendly-snippets`; signature help; the menu opens by
  itself on the `:` command line (not for `/` searches), where `Tab` /
  `S-Tab` pick and `Left` / `Right` still move the cursor.
- **Diagnostics:** an icon in the gutter, underlined, the first line of the
  message at the end of other lines (warnings and errors only; info and
  hints are in the gutter) and the whole message (every severity) below the
  cursor line; the cursor line doesn't show it twice. `Space e` shows the
  line's diagnostics in a float with their source. `Space x x` puts every
  diagnostic of the open buffers into the quickfix list (the error list;
  `Enter` jumps, `:cnext`/`:cprev`), `Space f d` is the same as a picker.
- **Code actions:** a bulb (`󰌵`) at the end of the cursor line when a
  language server has code actions for it (one request after each pause of
  `updatetime`, only to servers that offer them); `Space c a` lists them.
  **Inlay hints** are on where the server supports them (`Space c h`
  toggles); `lua_ls` gets `hint.enable`.

### Finding and moving

- **Pickers** (`fzf-lua`, with preview): files, recent files, grep, the word
  under the cursor, buffers, help, keys, commands, diagnostics, workspace
  symbols; with a language server `gd`, `grr`, `gri` and `gO` keep Neovim's
  meaning but open fzf-lua's lists (a single result jumps there).
- **Search and replace** in the project with a preview: `grug-far.nvim`
  (`Space s r`, prefilled with the word or the visual selection; ripgrep).
- **Where am I:** `dropbar.nvim` breadcrumbs in the winbar and
  `nvim-treesitter-context` (the enclosing function or block stays on top,
  at most 3 lines), both only in file buffers: not on the start sheet, the
  cheat sheet, quickfix or the debug panel.
- **Treesitter** with all grammars (highlighting, folds), **gitsigns**,
  **which-key**, `mini.nvim` (statusline, pairs, surround, text objects, file
  explorer, icons; stylix's colors use `mini.base16`), **direnv.vim**.
  Grammars come from Nix: `:TSInstall` is not used.
- **Built in (Neovim 0.12):** `:Undotree` (`nvim.undotree`, `Space u`) and
  `nvim.difftool`: `:DiffTool left right` compares two files or two
  directories (a quickfix list of changed files, each opened as a diff), and
  `nvim -d dir1 dir2` does the same. Floats have rounded borders
  (`winborder`).
- `.editorconfig` is honored by Neovim itself.

### Git

- **Git changes** (`gitsigns`): `]h`/`[h`, `Space h` stage, reset, preview,
  blame, diff.
- **neogit** (with `codediff.nvim` as its diff view): `Space g g` opens the
  status (`s` stage, `u` unstage, `x` discard, `c` commit, `b` branch, `l`
  log, `r` rebase, `Z` stash, `m` merge, `?` every popup); `Space g c` /
  `g l` / `g b` open the commit, log and branch popups directly.
- **Commit message:** written in a buffer (Insert mode when it is empty;
  with `commit.verbose` the diff is below it): `:wq` commits,
  `Ctrl-c Ctrl-k` aborts.
- **Diffs:** `d` in the status opens the diff popup, `d d` the file under
  the cursor in codediff (side by side, VS Code's diff algorithm, its own
  highlights, not Vim's diff mode; `]c`/`[c` hunks, `]f`/`[f` files, `-`
  stage the file, `Space h s`/`h u`/`h r` the hunk, `g?` its keys, `q`
  closes). `Space g d` opens every change of the work tree and the index in
  it, `Space g h` the history of the file (`:CodeDiff history` the
  repository's). Inside a codediff tab its keys win: `Space e` focuses its
  file list, `Space b` hides it, `gc` folds unchanged lines.
- **Merge conflict:** `s` on the unmerged file in the status opens
  codediff's 3-way view, theirs and ours on top, the result below;
  `Space c o` takes ours, `c t` theirs, `c b` both, `c x` the base (upper
  case: every conflict of the file), `]x`/`[x` the next conflict; `:w` in
  the result window and `q`, and neogit stages the file.
- **Local only:** everything is local git: no forge, no account. Only what
  you ask for reaches a remote: fetch, pull, push, the tag popup's prune
  (`git ls-remote --tags`, then a push) and codediff's `pr` subcommand;
  neogit's fetch after a checkout is off (its default
  `fetch_after_checkout = false`). codediff's diff library is built by Nix;
  its file watcher, a binary it would download, is off
  (`CODEDIFF_WATCHER_NO_AUTO_INSTALL`), so an open view refreshes by polling
  git every 500 ms.
- **Signed commits** (`commit.gpgSign`, `components/git/gitconfig`): git
  asks gpg-agent, which shows pinentry-gnome3's dialog and waits for the
  YubiKey's touch outside Neovim; a passphrase or PIN prompt on the terminal
  instead (`Enter passphrase`, `Enter PIN for`) neogit asks for in the
  command line. Without a graphical session (over SSH, on a TTY)
  pinentry-gnome3 falls back to its curses prompt, which neogit's
  pseudo-terminal doesn't show (table above).

### Debugging and tests

- **Debugging:** `nvim-dap` with `nvim-dap-view` (the panel: scopes,
  watches, breakpoints, threads, exceptions, REPL; values inline in the code).
  `F5` offers the configurations of the file type: the project's
  (`.nvim.lua`, a language pack's, e.g. "build and debug") and
  `.vscode/launch.json`'s, except those that need VS Code (`preLaunchTask`,
  `pipeTransport`, e.g. from `winvm vscode setup`); the base has none. The
  debugger comes from the project's dev shell like its language server. The
  panel opens with the session and stays after it on the REPL tab, which has
  the program's output; `Space d v` hides it.
- **Tests** (`neotest`): run the nearest test, the file's or all, debug the
  nearest (nvim-dap), a summary of all tests with their results, a test's
  output, the output panel, stop. Results show as signs and failures as
  diagnostics. The base has no adapter: a project adds its own
  (`setup_project`, below).

### Build, check, terminal

Own Lua on Neovim's built-ins, no plugin (`overseer.nvim` and
`toggleterm.nvim` are unmaintained by G-15's rule).

- **Build** (`Space m b`): builds the project in the background
  (`vim.system`) and puts the output, parsed with an errorformat, into the
  quickfix list: it opens (the cursor stays in the code) when the build fails
  and closes when it succeeds; a notification says that it started and how
  it ended, with the duration. A failed build without an error at a file
  position (a failed restore, a missing tool) puts its output as it is into
  the list. `Space m b` during a build stops it and starts again, `Space m s`
  stops it (the whole process group: `sh` and what it started); quitting
  Neovim stops it too.
- **Check** (`Space m c`): runs the project's check in a terminal split at
  the bottom (tests and linters print long, coloured output in their own
  formats, which an errorformat would mangle), the cursor stays in the code,
  a notification gives the result (`Space m s` stops it: "Check stopped");
  running it again replaces the split.
- **Which command:** from `.nvim.lua` (below; a language pack sets them),
  else from the nearest marker above the file, in one directory the first
  of: `Makefile` (`make` / `make check`), `flake.nix` (`nix build` /
  `nix flake check`; after the Makefile, as a flake next to one is often only
  its dev shell). The errorformat is `vim.g.build_efm`, else the global
  `errorformat`. Paths in the output count from the directory the command
  ran in.
- **Terminal** (`Space m t` or `Ctrl-/`, also inside it): shows or hides one
  terminal for all tabs (a bottom split, 30 % of the height, in Terminal
  mode); its shell keeps running while it is hidden and starts in the
  project (the nearest `.git` or `flake.nix`) with Neovim's environment, so
  direnv's dev shell is in it. `Esc` stays the shell's (vi mode, programs);
  `Ctrl-\ Ctrl-n` goes to Normal mode (`i` types again). As the last window
  of a tab it gives its place to the buffer used last. After its shell
  exited the next toggle starts a new one.

### Formatting and lint

- **Formatting** (`conform.nvim`): in a project with `treefmt.toml` (or
  `.treefmt.toml`) and `treefmt` on `PATH`, a saved file has the bytes
  `nix fmt` gives it, and format on save is on
  (`vim.g.format_on_save = false` in `.nvim.lua` turns it off). Without
  treefmt the language server formats, on save only with
  `vim.g.format_on_save = true`. `Space c f` formats the file or the
  selection either way. Format on save waits up to 5 s (some formatters take
  over 1 s), then saves the file as it is.
- **What treefmt formats:** a file treefmt excludes or no formatter matches
  stays as it is, as with `nix fmt`: no language server, no error (even with
  `on-unmatched = "fatal"`). Neovim asks treefmt about the real path when the
  file opens (`treefmt --stdin <path>`, which runs the formatter on empty
  input), once per file and `treefmt.toml` version. Without the `treefmt`
  binary: one notice (table above).
- **The copy:** treefmt formats a copy of the buffer next to the file,
  `.conform.<n>.<name>`, so it sees the project's config (`.editorconfig`, a
  formatter's own config files), git or not; the copy is gone when the save
  ends, also after a timeout and `:wq` (treefmt runs under `timeout`, whose
  process group is stopped with it, and Neovim removes its own copies at
  exit). Includes that name a whole file (`{,**/}.envrc`, `.gitignore`,
  `Makefile`) don't match the copy's name: those files are left alone on
  save (`nix fmt` still formats them). A formatter that must not run on a
  copy (rustfmt follows `mod x;` from it) gets its own entry from the
  project: `require('conform').formatters_by_ft.<filetype>` in `.nvim.lua`
  (the rust template's does that).
- **Lint inline:** `typos-lsp` (spelling) and `markdownlint-cli2` for
  Markdown (`nvim-lint`, on opening, saving and leaving Insert mode), each
  only when the project's dev shell has it. markdownlint reads the buffer and
  runs in the directory of the nearest `.markdownlint-cli2.{jsonc,yaml,cjs}`
  or `.markdownlint.{json,jsonc,yaml}` (a nested project has its own), else
  the git root, so it uses that config; `--no-globs` keeps it from linting
  the files the config's `globs` list as well.

### Cheat sheets

In `home/flodet/_shared/components/neovim/`. Neovim started without a file
shows `start.txt` instead of its intro, the first steps (write, save, quit,
undo, open a file, search, help) in 21 lines of at most 52 columns, so it
fits an 80×24 terminal. It is drawn into the empty buffer (virtual lines;
the buffer stays empty) until you type or open a file. `Space ?` or
`:Cheatsheet` opens `cheatsheet.txt`, the longer page (modes, files, moving,
search, editing, code, git, debugging, tests, build and terminal, windows);
`q` goes back. Their format: `# ` a heading, two spaces and a key in 13
columns then its meaning, other lines plain. The flake check `neovim` drives
both in tmux. Longer lessons: `:Tutor`, `:help`.

## Projects extend it

Every project brings its own tools through its flake and direnv
(`.envrc`: `use flake`):

1. **Server and formatter in the dev shell.** Add the language server to the
   flake's `devShells.default` packages and enable it in `.nvim.lua`:
   `vim.lsp.enable('<name>')` (nvim-lspconfig's name). Neovim started in the
   project (or `:cd` into it, direnv.vim loads the environment) starts it,
   and the project's version wins over a global one. For formatting and lint
   the dev shell adds `treefmt` with the formatters its `treefmt.toml` names
   (the flake's `formatter` runs the same, so `nix fmt` and saving agree),
   `typos-lsp` (with `_typos.toml`) and `markdownlint-cli2` (with
   `.markdownlint-cli2.jsonc`).
2. **Settings, other servers, format on save: `.nvim.lua`** in the project
   root, committed. Neovim runs it (`'exrc'`, also from parent directories)
   only after you trust it, and asks again after every change, so read it
   first: it is code. At the prompt press `v`, read it in the window that
   opens, then `:trust` there (not in another buffer: table above). Example:

   ```lua
   vim.lsp.config('<name>', { settings = { ... } })   -- a server's settings (nvim-lspconfig's names)
   vim.lsp.enable('<name>')       -- the project's language server
   vim.g.format_on_save = true    -- LSP format on save; with treefmt.toml on by default, false turns it off
   vim.g.build_cmd = 'make -j8'   -- Space m b (a shell command, in the project root)
   vim.g.build_efm = '%f:%l:%c: %m'   -- its errorformat (:help errorformat), else the global 'errorformat'
   vim.g.check_cmd = 'nix flake check' -- Space m c, in a terminal
   require('lint').linters_by_ft.yaml = { 'yamllint' }   -- more linters (nvim-lint's names)
   ```

   - With `treefmt.toml`, a project's own format-on-save code in `.nvim.lua`
     is redundant: treefmt formats every file as `nix fmt` does, ahead of any
     language server. That covers the project templates' workarounds
     (`lua_ls`'s formatter switched off, the `stylua` language server with
     treefmt's flags, the LaTeX template's `BufWritePre` autocmd that runs
     `tex-fmt`, together with its `vim.g.format_on_save = true`).
   - More debug configurations: `.vscode/launch.json` (nvim-dap reads it),
     or `require('dap').adapters` / `.configurations.<filetype>` in
     `.nvim.lua`.
   - Rust, C# and TypeScript: the templates (`~/Projects/templates/rust`,
     `dotnet`, `web`) carry each language's pack and `.nvim.lua`
     (rustaceanvim and crates.nvim with lldb; easy-dotnet.nvim with
     EasyDotnet, roslyn_ls and netcoredbg; the TypeScript server), their
     keys, limits and tests; their `AGENTS.md` describes them.
   - Larger configs can live in `.nvim/lsp/<name>.lua` with
     `vim.opt.runtimepath:append('.nvim')` in `.nvim.lua` (`:help 'exrc'`).
   - The commands run with `sh -c` in the directory of the marker found
     (`Makefile`, `flake.nix`), else the working directory; `vim.b.build_cmd`
     and the other `vim.b.*` win over `vim.g.*`, e.g. for one file type in a
     `FileType` autocmd. A build's file paths count from that directory.
     Every build's end, a stopped one's too, fires `User BuildFinished`.

3. **Plugins: a pack from the dev shell**
   ([ADR 0010](adr/0010-language-tooling-in-projects.md)), next section.

This repository's own `.nvim.lua` points `nixd` at the flake for NixOS and
home-manager option completion, turns on format on save and makes
`Space m b` evaluate every output (`nix flake check --no-build`: the flake
has no default package for `nix build`; `at file:line:col:` in nix's output
jumps) and `Space m c` run `nix run .#check`.

### Plugins from the project

The dev shell exports `NVIM_PROJECT_PACKS`, a colon-separated list of
directories laid out as Vim packages (`pack/<name>/start/<plugin>`,
`pack/<name>/opt/<plugin>`); nixpkgs' `vimUtils.packDir` builds one from
`vimPlugins`. Neovim appends each directory to `packpath` once you trust it:
the same prompt as for `.nvim.lua`, where `a` (allow) trusts it, or
`:trust <dir>`.

- **Trust:** a directory is trusted by its resolved path, not its content: a
  store path gets a new name, and so a new prompt, when its content changes,
  while a writable directory stays trusted whatever is put into it later
  (keep packs in the store). A directory you ignore at the prompt stays
  skipped until Neovim restarts, also after `:trust <dir>`. A missing
  directory or a path with `, [ ] * ? { } \` is skipped with a warning
  (table above).
- **When they load:** started inside the dev shell, the packs are there
  before the project's `.nvim.lua` runs: it can `require` the start plugins'
  modules (their `plugin/` files run after it, as for every start plugin)
  and `vim.cmd.packadd` the opt ones. When direnv.vim loads the project
  after startup (`User DirenvLoaded`), the packs come then and only their
  start plugins' `plugin/` files are sourced: not `after/plugin/` or
  `ftdetect/`, and `FileType` already fired for open buffers, and
  `.nvim.lua` ran at startup only, so quit and start Neovim in the project
  for the full effect.
- **Setting them up:** the project's `.nvim.lua` sets the plugins up with
  their own and Neovim's APIs, nothing from the base:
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
`plenary.nvim`, ...) would then be there twice: `require` finds the base's
copy, but both copies' `plugin/` files run. So a pack lists only plugins the
base lacks and drops the dependencies the base has:
`(pkgs.vimPlugins.neotest-some.overrideAttrs { dependencies = [ ]; })`
(a dependency the base lacks stays listed in `start` or `opt`).

### What the flake checks prove

The flake check `neovim-packs` (`packs-test.sh`) proves the packs with a
dummy pack: loaded only with the variable and a trusted directory, required
from a trusted `.nvim.lua`, an opt plugin added by it, start plugins sourced
once, also when direnv loads after startup, the resolved path on
`packpath`, a warning for a missing directory or one with a comma or glob
characters, and an untrusted `.nvim.lua` doesn't run.

The flake check `neovim` (`test.sh`) proves the hooks a pack's `.nvim.lua`
uses, with language-free fakes: a language server (in-process) attaches and
gets the base's keys, a debug adapter (a fake DAP server run by `nvim -l`)
stops at `F9`'s breakpoint from `F5` and ends with its output in the REPL, a
neotest adapter (`setup_project`) runs a passing and a failing test, a
conform formatter formats on save, and `vim.g.build_cmd` / `build_efm` put
the build's error into the quickfix list.

## Limits

- A server that already started with a global binary keeps running after
  direnv switches `PATH`; `:lsp restart` (or reopening Neovim in the project)
  picks up the project's version.
- Neovim may draw `lua_ls`'s inlay hints only after the first edit of the
  buffer (upstream; they are enabled from the start). Seen on 0.12.6; the
  lock now has 0.12.7, not tested again.
- A project's packs stay loaded after you leave it (`:cd`, direnv
  unloads): plugins cannot be unloaded; restart Neovim.
- `.nvim.lua` and `.envrc` are code that runs in your editor and shell,
  outside any agent sandbox. Review changes an agent made to them before
  `:trust` or `direnv allow`.

## Plugin choices (G-15, G-20)

Plugins added for G-15 and why they count as maintained (in the locked
nixpkgs, not archived, a commit since 2026-05-29; the date is that of the
locked version):

| Plugin                         | Locked version                                                | Commit date                      |
| ------------------------------ | ------------------------------------------------------------- | -------------------------------- |
| `friendly-snippets`            | 0-unstable-2026-11-08                                         | 2026-11-08                       |
| `grug-far.nvim`                | 1.6.78 (luarocks, commit `11595bf`)                           | 2026-08-13                       |
| `dropbar.nvim`                 | 14.2.1-unstable-2026-11-15                                    | 2026-11-15                       |
| `nvim-treesitter-context`      | 1.0.0-unstable-2026-10-09                                     | 2026-10-09                       |
| `conform.nvim`                 | 9.1.0-unstable-2026-08-11 (commit `016802d`)                  | 2026-08-11                       |
| `nvim-lint`                    | 05-unstable-2026-11-19 (commit `6bf29b9`, Codeberg)           | 2026-11-19                       |
| `neotest`                      | 5.20.0 (commit `1c529a1`; upstream's last commit 2026-08-16)  | 2026-07-24                       |
| `nvim-nio` (neotest's library) | 1.10.1 (commit `21f5324`; upstream's last commit 2026-07-15)  | 2025-01-20                       |
| `neogit`                       | 3.0.0-unstable-2026-11-17 (upstream's last commit 2026-11-24) | 2026-11-17                       |
| `codediff.nvim`                | 4.0.8 (tag `v4.0.8`)                                          | after 2026-11-13 (v4.0.6's date) |

`rustaceanvim`, `crates.nvim` and `easy-dotnet.nvim` (G-15) moved to the
templates' language packs (G-20). Not used, though common: `trouble.nvim`
(last commit 2025-10), `snacks.nvim`, `overseer.nvim` (2026-05),
`toggleterm.nvim` (2025-03), `diffview.nvim` (2024). G-15's assumptions and
its maintenance rule are in git history: `git show 7200ae5:docs/goals.md`.
