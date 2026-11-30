-- Base Neovim config (home/flodet/_shared/components/neovim, docs/neovim.md).
-- Language servers and formatters come from PATH: the project's dev shell
-- (direnv) first, then the few defaults Nix puts on nvim's own PATH.
-- Projects extend this with a trusted .nvim.lua (see 'exrc').

vim.g.mapleader = ' '
vim.g.maplocalleader = ' '
vim.g.direnv_silent_load = 1 -- no "direnv: loading" lines in the message area

local o = vim.opt
o.number = true
o.relativenumber = true
o.signcolumn = 'yes'
o.cursorline = true
o.scrolloff = 8
o.splitright = true
o.splitbelow = true
o.ignorecase = true
o.smartcase = true
o.undofile = true
o.clipboard = 'unnamedplus'
o.updatetime = 250
o.list = true
o.listchars = { tab = '» ', trail = '·', nbsp = '␣' }
o.foldlevelstart = 99
o.completeopt = { 'menu', 'menuone', 'noselect', 'popup' }
o.winborder = 'rounded' -- floats: hover, signature, diagnostics, pickers
-- Project config: .nvim.lua in the working directory and its parents, only
-- after `:trust` (Neovim asks on first sight and after every change).
o.exrc = true

-- Plugins from the project: its dev shell exports NVIM_PROJECT_PACKS, a
-- colon-separated list of directories laid out as Vim packages
-- (pack/*/start/*, pack/*/opt/*). Each goes onto 'packpath' once the
-- directory is trusted (the exrc prompt, (a)llow, or `:trust <dir>`): at
-- startup before the project's .nvim.lua runs, so it can require them and
-- `packadd` the opt ones, or when direnv.vim loads the project later.
local project_packs = {} -- every directory seen, trusted or not: one prompt or warning each
local function load_project_packs()
  for entry in vim.gsplit(vim.env.NVIM_PROJECT_PACKS or '', ':', { trimempty = true }) do
    -- the resolved path: what is trusted (vim.secure resolves it too) is what loads
    local dir = vim.uv.fs_realpath(entry) or entry
    if not project_packs[dir] then
      project_packs[dir] = true
      if vim.fn.isdirectory(dir) == 0 then
        vim.notify('NVIM_PROJECT_PACKS: ' .. entry .. ' is not a directory, skipped', vim.log.levels.WARN)
      elseif dir:find('[,%[%]*?{}\\]') then
        -- 'packpath' splits at commas, the plugin/ glob below reads the rest as a pattern
        vim.notify(
          'NVIM_PROJECT_PACKS: ' .. dir .. ' has one of , [ ] * ? { } \\ in its path, skipped',
          vim.log.levels.WARN
        )
      elseif vim.secure.read(dir) then
        o.packpath:append(dir)
        -- after startup Neovim no longer sources start plugins itself
        if vim.v.vim_did_init == 1 then
          for _, ext in ipairs({ 'vim', 'lua' }) do
            for _, file in ipairs(vim.fn.glob(dir .. '/pack/*/start/*/plugin/**/*.' .. ext, false, true)) do
              vim.cmd.source(vim.fn.fnameescape(file))
            end
          end
        end
      end
    end
  end
end
load_project_packs()
vim.api.nvim_create_autocmd('User', { pattern = 'DirenvLoaded', callback = load_project_packs })

-- Diagnostics: an icon in the gutter, underlined, the first line of the
-- message at the end of other lines (warnings and errors; info and hints only
-- in the gutter) and the whole message below the cursor line (all of them).
-- virtual_text skips the cursor line (current_line = false), so the cursor
-- line doesn't show it twice.
local severity = vim.diagnostic.severity
vim.diagnostic.config({
  severity_sort = true,
  underline = true,
  signs = {
    text = { [severity.ERROR] = '󰅚', [severity.WARN] = '󰀪', [severity.INFO] = '󰋽', [severity.HINT] = '󰌶' },
  },
  virtual_text = {
    current_line = false,
    severity = { min = severity.WARN },
    format = function(d)
      return d.message:match('[^\n]*')
    end,
  },
  virtual_lines = { current_line = true },
  float = { source = true },
})

-- UI and editing helpers
require('mini.icons').setup()
MiniIcons.mock_nvim_web_devicons()
require('mini.statusline').setup()
require('mini.pairs').setup()
require('mini.surround').setup()
require('mini.ai').setup()
local map = vim.keymap.set
local gitsigns = require('gitsigns')
gitsigns.setup({
  on_attach = function(buf)
    local function hunk(mode, key, fn, desc)
      map(mode, key, fn, { buffer = buf, desc = desc })
    end
    local function lines(fn)
      return function()
        fn({ vim.fn.line('.'), vim.fn.line('v') })
      end
    end
    hunk('n', ']h', function()
      gitsigns.nav_hunk('next')
    end, 'Next change (git hunk)')
    hunk('n', '[h', function()
      gitsigns.nav_hunk('prev')
    end, 'Previous change (git hunk)')
    hunk('n', '<leader>hs', gitsigns.stage_hunk, 'Stage the change')
    hunk('x', '<leader>hs', lines(gitsigns.stage_hunk), 'Stage the lines')
    hunk('n', '<leader>hr', gitsigns.reset_hunk, 'Undo the change (reset)')
    hunk('x', '<leader>hr', lines(gitsigns.reset_hunk), 'Undo the lines (reset)')
    hunk('n', '<leader>hp', gitsigns.preview_hunk, 'Show the change')
    hunk('n', '<leader>hb', function()
      gitsigns.blame_line({ full = true })
    end, 'Who changed the line (blame)')
    hunk('n', '<leader>hd', gitsigns.diffthis, 'Diff against the index')
  end,
})
require('which-key').setup({ preset = 'helix' })
require('which-key').add({
  { '<leader>c', group = 'Code' },
  { '<leader>f', group = 'Find' },
  { '<leader>h', group = 'Git changes' },
  { '<leader>s', group = 'Search and replace' },
  { '<leader>x', group = 'Errors' },
})

local fzf = require('fzf-lua')
fzf.setup({})
map('n', '<leader>ff', fzf.files, { desc = 'Find files' })
map('n', '<leader>fo', fzf.oldfiles, { desc = 'Recent files' })
map('n', '<leader>fg', fzf.live_grep, { desc = 'Grep' })
map('n', '<leader>fw', fzf.grep_cword, { desc = 'Grep the word' })
map('n', '<leader>fb', fzf.buffers, { desc = 'Buffers' })
map('n', '<leader>fh', fzf.helptags, { desc = 'Help' })
map('n', '<leader>fk', fzf.keymaps, { desc = 'Keys' })
map('n', '<leader>fc', fzf.commands, { desc = 'Commands' })
map('n', '<leader>fr', fzf.resume, { desc = 'Resume last picker' })
map('n', '<leader>fd', fzf.diagnostics_workspace, { desc = 'Diagnostics' })
map('n', '<leader>fs', fzf.lsp_live_workspace_symbols, { desc = 'Workspace symbols' })
map('n', '<leader>e', vim.diagnostic.open_float, { desc = 'Line diagnostics' })
-- the error list: every diagnostic of the open buffers in the quickfix list
map('n', '<leader>xx', function()
  vim.diagnostic.setqflist({ title = 'Diagnostics' })
end, { desc = 'Error list (quickfix)' })

-- Search and replace in the project, with a preview (grug-far.nvim)
map('n', '<leader>sr', function()
  require('grug-far').open({ prefills = { search = vim.fn.expand('<cword>') } })
end, { desc = 'Search and replace (word)' })
map('x', '<leader>sr', function()
  require('grug-far').with_visual_selection()
end, { desc = 'Search and replace (selection)' })

-- Breadcrumbs (dropbar) and the enclosing function on top (treesitter-context),
-- only in file buffers: not on the start sheet, cheat sheet, quickfix or the
-- debug panel.
local dropbar_enable = require('dropbar.configs').opts.bar.enable
require('dropbar').setup({
  bar = {
    enable = function(buf, win, info)
      return vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == '' and dropbar_enable(buf, win, info)
    end,
  },
})
require('treesitter-context').setup({
  max_lines = 3,
  on_attach = function(buf)
    return vim.bo[buf].buftype == ''
  end,
})

-- Git: neogit (status, stage, commit, branches, log, rebase, stash; ? in its
-- status lists the keys) with codediff.nvim as its diff view (d), also for
-- file history and merge conflicts (s on a conflicted file). The commit
-- message is a buffer here: write and close it to commit. Local only.
-- codediff's diff library comes from Nix; its file watcher (a binary it would
-- download) stays off: open views refresh by polling git every 500 ms.
-- shortcut: polling instead of the watcher, until nixpkgs packages codediff-watcher
vim.env.CODEDIFF_WATCHER_NO_AUTO_INSTALL = '1'
local neogit = require('neogit')
neogit.setup({ diff_viewer = 'codediff', integrations = { diffview = false } })
require('which-key').add({ { '<leader>g', group = 'Git' } })
map('n', '<leader>gg', neogit.open, { desc = 'Git status (neogit)' })
for key, popup in pairs({ c = 'commit', l = 'log', b = 'branch' }) do
  map('n', '<leader>g' .. key, function()
    neogit.open({ popup })
  end, { desc = 'Git ' .. popup })
end
map('n', '<leader>gd', '<cmd>CodeDiff<cr>', { desc = 'Git diff: the changes (work tree, index)' })
map('n', '<leader>gh', '<cmd>CodeDiff history %<cr>', { desc = 'Git history of the file' })

-- Built in: the undo tree (:Undotree) and :DiffTool left right (directories
-- too, also `nvim -d dir1 dir2`)
vim.cmd.packadd('nvim.undotree')
vim.cmd.packadd('nvim.difftool')
map('n', '<leader>u', '<cmd>Undotree<cr>', { desc = 'Undo tree' })

-- File explorer: l opens, h goes up, q closes; edit names and = applies (g? help)
require('mini.files').setup()
map('n', '<leader>fe', function()
  local file = vim.api.nvim_buf_get_name(0)
  MiniFiles.open(vim.uv.fs_stat(file) and file or nil)
end, { desc = 'File explorer' })

-- Cheat sheets: start.txt and cheatsheet.txt next to this file (paths from
-- default.nix). Their format: "# " starts a heading; "  KEY" in 13 columns,
-- then what it does; other lines are plain text. start.txt replaces Neovim's
-- intro at a start without files, drawn into the empty buffer (virtual
-- lines: the buffer stays empty) until you type or open a file. Space ?
-- opens cheatsheet.txt as a page; q goes back.
o.shortmess:append('I')
local start_ns = vim.api.nvim_create_namespace('cheatsheet')
local page_ns = vim.api.nvim_create_namespace('cheatsheet-page')

-- a sheet's line as { text, highlight } chunks
local function sheet_chunks(line)
  if line:sub(1, 2) == '# ' then
    return { { line:sub(3), 'Title' } }
  elseif line:match('^  %S') then
    return { { '  ' }, { line:sub(3, 15), 'Special' }, { line:sub(16) } }
  end
  return { { line } }
end

local function read_sheet(file)
  local lines = vim.fn.readfile(file)
  local width = 0
  for _, line in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(line))
  end
  return lines, width
end

local function draw_start(buf)
  local lines, width = read_sheet(vim.g.cheatsheet_start_file)
  local left = string.rep(' ', math.max(0, math.floor((vim.o.columns - width) / 2) - 3))
  local virt = {}
  for _ = 1, math.max(0, math.floor((vim.o.lines - #lines) / 2) - 3) do
    table.insert(virt, { { '' } })
  end
  for _, line in ipairs(lines) do
    table.insert(virt, { { left }, unpack(sheet_chunks(line)) })
  end
  vim.api.nvim_buf_clear_namespace(buf, start_ns, 0, -1)
  vim.api.nvim_buf_set_extmark(buf, start_ns, 0, 0, { virt_lines = virt })
end

vim.api.nvim_create_autocmd('VimEnter', {
  callback = function()
    local buf = vim.api.nvim_get_current_buf()
    local empty = vim.api.nvim_buf_get_name(buf) == ''
      and vim.api.nvim_buf_line_count(buf) == 1
      and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ''
    if vim.fn.argc() ~= 0 or not empty then
      return
    end
    draw_start(buf)
    local group = vim.api.nvim_create_augroup('cheatsheet-start', { clear = true })
    vim.api.nvim_create_autocmd('VimResized', {
      group = group,
      callback = function()
        if vim.api.nvim_buf_is_valid(buf) then
          draw_start(buf)
        end
      end,
    })
    vim.api.nvim_create_autocmd({ 'InsertEnter', 'TextChanged', 'BufLeave' }, {
      group = group,
      buffer = buf,
      once = true,
      callback = function()
        vim.api.nvim_buf_clear_namespace(buf, start_ns, 0, -1)
        vim.api.nvim_del_augroup_by_id(group)
      end,
    })
  end,
})

local function cheatsheet_page()
  local lines = read_sheet(vim.g.cheatsheet_file)
  local buf = vim.api.nvim_create_buf(false, true)
  local texts, marks = {}, {}
  for i, line in ipairs(lines) do
    local text = ''
    for _, chunk in ipairs(sheet_chunks(line)) do
      if chunk[2] then
        table.insert(marks, { i - 1, #text, #text + #chunk[1], chunk[2] })
      end
      text = text .. chunk[1]
    end
    texts[i] = text
  end
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, texts)
  for _, m in ipairs(marks) do
    vim.api.nvim_buf_set_extmark(buf, page_ns, m[1], m[2], { end_col = m[3], hl_group = m[4] })
  end
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = 'wipe'
  vim.bo[buf].filetype = 'cheatsheet'
  vim.api.nvim_win_set_buf(0, buf)
  for _, opt in ipairs({ 'number', 'relativenumber', 'list', 'cursorline' }) do
    vim.wo[0][0][opt] = false
  end
  vim.wo[0][0].signcolumn = 'no'
  map('n', 'q', function()
    if vim.fn.buflisted(vim.fn.bufnr('#')) == 1 then
      vim.cmd.buffer('#')
    else
      vim.cmd.enew()
    end
  end, { buffer = buf, desc = 'Back' })
end
vim.api.nvim_create_user_command('Cheatsheet', cheatsheet_page, { desc = 'Show the cheat sheet' })
map('n', '<leader>?', cheatsheet_page, { desc = 'Cheat sheet' })

-- Treesitter: all grammars are installed by Nix; highlight and fold with
-- them where a parser exists, plain Vim syntax elsewhere.
vim.api.nvim_create_autocmd('FileType', {
  callback = function(ev)
    if pcall(vim.treesitter.start, ev.buf) then
      vim.wo[0][0].foldmethod = 'expr'
      vim.wo[0][0].foldexpr = 'v:lua.vim.treesitter.foldexpr()'
    end
  end,
})

-- Completion (blink.cmp). Tab takes the selected item or the first one (shown
-- as ghost text) and jumps to a snippet's next field; Enter takes an item only
-- after C-n/C-p/arrows picked it, else it is a new line. Snippets: friendly-snippets.
require('blink.cmp').setup({
  keymap = { preset = 'super-tab', ['<CR>'] = { 'accept', 'fallback' } },
  completion = {
    list = { selection = { preselect = false } },
    ghost_text = { enabled = true, show_without_selection = true },
    documentation = { auto_show = true },
  },
  -- the menu opens by itself for : commands (and in the command-line window,
  -- blink's default), not for / searches. Left/Right move the cursor, not the
  -- selection: the menu is open while typing.
  cmdline = {
    keymap = { preset = 'cmdline', ['<Left>'] = false, ['<Right>'] = false },
    completion = {
      menu = {
        auto_show = function(ctx)
          return vim.fn.getcmdtype() == ':' or ctx.mode == 'cmdwin'
        end,
      },
    },
  },
  signature = { enabled = true },
})
vim.lsp.config('*', { capabilities = require('blink.cmp').get_lsp_capabilities() })

-- Language servers. Definitions come from nvim-lspconfig; a server is enabled
-- once its binary is on PATH, so adding it to a dev shell is all a project
-- needs. Neovim's defaults: K hover, grn rename, gra code action, [d ]d
-- diagnostics; grr, gri, gO and gd open fzf-lua's lists (LspAttach below).
local servers = {
  nixd = 'nixd',
  lua_ls = 'lua-language-server',
  bashls = 'bash-language-server',
  -- rust-analyzer: rustaceanvim starts it (Rust, at the end)
  roslyn_ls = 'roslyn-language-server',
  ts_ls = 'typescript-language-server',
  basedpyright = 'basedpyright-langserver',
  ruff = 'ruff',
  clangd = 'clangd',
  gopls = 'gopls',
  jsonls = 'vscode-json-language-server',
  yamlls = 'yaml-language-server',
  taplo = 'taplo',
  marksman = 'marksman',
  typos_lsp = 'typos-lsp', -- spelling; reads the project's _typos.toml
}

vim.lsp.config('nixd', { settings = { nixd = { formatting = { command = { 'nixfmt' } } } } })
vim.lsp.config('lua_ls', {
  settings = {
    Lua = {
      runtime = { version = 'LuaJIT' },
      workspace = { library = { vim.env.VIMRUNTIME }, checkThirdParty = false },
      hint = { enable = true }, -- inlay hints: parameter names, types
    },
  },
})

local function enable_available()
  for name, bin in pairs(servers) do
    if vim.fn.executable(bin) == 1 then
      vim.lsp.enable(name)
    end
  end
end
enable_available()
-- direnv.vim loads a project's environment after startup (nvim started
-- outside the project, :cd): pick up the servers its dev shell brought.
vim.api.nvim_create_autocmd('User', { pattern = 'DirenvLoaded', callback = enable_available })

vim.api.nvim_create_autocmd('LspAttach', {
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if not client then
      return
    end
    local opts = function(desc)
      return { buffer = ev.buf, desc = desc }
    end
    -- Neovim's keys, with fzf-lua's lists and preview (one result: jumps there)
    map('n', 'gd', fzf.lsp_definitions, opts('Go to definition'))
    map('n', 'grr', fzf.lsp_references, opts('References'))
    map('n', 'gri', fzf.lsp_implementations, opts('Implementations'))
    map('n', 'gO', fzf.lsp_document_symbols, opts('Symbols of the file'))
    map('n', 'gD', vim.lsp.buf.declaration, opts('Go to declaration'))
    map({ 'n', 'x' }, '<leader>ca', vim.lsp.buf.code_action, opts('Code actions'))
    if client:supports_method('textDocument/inlayHint') then
      vim.lsp.inlay_hint.enable(true, { bufnr = ev.buf })
    end
    map('n', '<leader>ch', function()
      vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = ev.buf }), { bufnr = ev.buf })
    end, opts('Toggle inlay hints'))
    if client:supports_method('textDocument/codeLens') then
      map('n', '<leader>cl', vim.lsp.codelens.run, opts('Run the code lens of the line'))
    end
    if client.name == 'rust-analyzer' then -- rustaceanvim's :RustLsp
      require('which-key').add({ { '<leader>r', group = 'Rust', buffer = ev.buf } })
      local function rust(key, cmd, desc)
        map('n', '<leader>r' .. key, function()
          vim.cmd.RustLsp(cmd)
        end, opts(desc))
      end
      rust('r', 'runnables', 'Run (cargo run, examples, benches)')
      rust('t', 'testables', 'Tests (in a terminal)')
      rust('d', 'debuggables', 'Debug (the targets rust-analyzer lists)')
      rust('m', 'expandMacro', 'Expand the macro')
      rust('e', 'explainError', 'Explain the error (rustc --explain)')
      rust('x', 'renderDiagnostic', 'The error as cargo prints it')
      rust('c', 'openCargo', 'Open Cargo.toml')
      rust('p', 'parentModule', 'Parent module')
    end
  end,
})
-- Code lenses (above functions: run, debug, references) where a server has them
vim.lsp.codelens.enable(true)

-- Formatting (conform.nvim). In a project with treefmt.toml (and treefmt on
-- PATH) a file is formatted as `nix fmt` formats it, on save unless .nvim.lua
-- sets `vim.g.format_on_save = false`; a file treefmt excludes or no formatter
-- matches stays as it is. Elsewhere the language server formats, on save only
-- with `vim.g.format_on_save = true`. treefmt gets a copy of the buffer next to
-- the file (.conform.<n>.<name>), whose name its excludes miss: whether it
-- formats the file is asked first, for the real path. Rust goes to
-- rust-analyzer, else rustfmt on stdin: rustfmt on a copy follows `mod x;`
-- (it rewrites the child modules on disk).
local conform = require('conform')
local copies = {} -- treefmt's copies (path -> buffer), for the cleanup at exit

-- the treefmt.toml directory, nil without one or without treefmt
local function treefmt_root(buf)
  local root = vim.fs.root(buf, { 'treefmt.toml', '.treefmt.toml' })
  if root and vim.fn.executable('treefmt') == 0 then
    vim.notify_once(root .. ' has a treefmt.toml, but treefmt is not on PATH: add treefmt to the dev shell')
    return nil
  end
  return root
end

-- Whether treefmt formats the file at path: `--stdin` reports "emitted 0
-- files" for one it excludes or nothing matches (else it runs the formatter on
-- empty input). Cached per path and treefmt.toml version, started at FileType;
-- wait = false only starts it.
local verdicts = {}
local function treefmt_formats(path, root, wait)
  local toml = vim.uv.fs_stat(root .. '/treefmt.toml') or vim.uv.fs_stat(root .. '/.treefmt.toml')
  local key = path .. '\0' .. (toml and toml.mtime.sec .. '.' .. toml.mtime.nsec or '')
  local verdict = verdicts[key]
  if verdict == nil then
    verdict = vim.system({ 'treefmt', '--stdin', '--no-cache', path }, { cwd = root, stdin = '' })
    verdicts[key] = verdict
  end
  if type(verdict) == 'boolean' or not wait then
    return verdict
  end
  -- only an explicit "no": a broken config still shows its error on the real run
  verdicts[key] = not (verdict:wait(10000).stderr or ''):find('emitted 0 files', 1, true)
  return verdicts[key]
end

-- the options to format buf with; nil: it stays as it is
local function format_opts(buf, saving)
  local on = vim.g.format_on_save
  if saving and on == false then
    return nil
  end
  local opts = { timeout_ms = 5000 } -- dotnet format takes over a second
  local root = treefmt_root(buf)
  if root then
    return treefmt_formats(vim.api.nvim_buf_get_name(buf), root, true) and opts or nil
  end
  local formatters, lsp = conform.list_formatters_to_run(buf)
  if (saving and not on) or (#formatters == 0 and not lsp) then
    return nil -- nothing formats this file: no "unavailable" message on every save
  end
  return opts
end

conform.setup({
  formatters_by_ft = { _ = { 'treefmt' }, rust = { 'rustfmt', lsp_format = 'prefer' } },
  default_format_opts = { lsp_format = 'fallback' },
  formatters = {
    treefmt = {
      -- timeout's process group: a formatter that outlives a killed treefmt
      -- would write the copy again
      command = 'timeout',
      args = function(_, ctx)
        copies[ctx.filename] = ctx.buf
        -- a copy no formatter matches stays as it is (also with on-unmatched =
        -- "fatal"); the copies' random names stay out of treefmt's cache
        return { '-k', '1', '30', 'treefmt', '--no-cache', '--on-unmatched', 'debug', ctx.filename }
      end,
    },
  },
  format_on_save = function(buf)
    return format_opts(buf, true)
  end,
})
map({ 'n', 'x' }, '<leader>cf', function()
  local opts = format_opts(0, false)
  if not opts then
    vim.notify('Nothing formats this file')
    return
  end
  conform.format(vim.tbl_extend('force', opts, { async = true }))
end, { desc = 'Format' })
vim.api.nvim_create_autocmd('FileType', {
  callback = function(ev)
    local root = vim.bo[ev.buf].buftype == '' and treefmt_root(ev.buf)
    if root then
      treefmt_formats(vim.api.nvim_buf_get_name(ev.buf), root, false)
    end
  end,
})
-- Conform removes a copy when its job ends, which can be after Neovim (a
-- timeout, then :wq): stop what still runs, then remove what is left.
vim.api.nvim_create_autocmd('VimLeavePre', {
  callback = function()
    local function left()
      return vim.tbl_filter(function(path)
        return vim.uv.fs_stat(path) ~= nil
      end, vim.tbl_keys(copies))
    end
    if not vim.wait(1000, function()
      return #left() == 0
    end, 20) then
      for _, path in ipairs(left()) do
        local buf = copies[path]
        local pid = vim.api.nvim_buf_is_valid(buf) and vim.b[buf].conform_pid -- its job hasn't ended
        if pid then
          vim.uv.kill(pid, 'sigterm')
        end
      end
      vim.wait(3000, function()
        return #left() == 0
      end, 20)
    end
    for _, path in ipairs(left()) do
      os.remove(path)
    end
  end,
})

-- Linters without a language server (nvim-lint), each only when its binary
-- is on PATH (the dev shell), run in the directory of the nearest linter
-- config (nested projects have their own), else the git root. Projects add
-- more in .nvim.lua:
-- require('lint').linters_by_ft.<filetype> = { '<linter>' }.
local lint = require('lint')
lint.linters_by_ft = { markdown = { 'markdownlint-cli2' } }
-- the buffer only (stdin), not also every file the config's "globs" list
table.insert(lint.linters['markdownlint-cli2'].args, 1, '--no-globs')
local lint_configs = { -- equal priority: the nearest one
  '.markdownlint-cli2.jsonc',
  '.markdownlint-cli2.yaml',
  '.markdownlint-cli2.cjs',
  '.markdownlint.json',
  '.markdownlint.jsonc',
  '.markdownlint.yaml',
}
-- FileType, not BufReadPost: at a file's BufReadPost its filetype isn't set yet
vim.api.nvim_create_autocmd({ 'FileType', 'BufWritePost', 'InsertLeave' }, {
  callback = function(ev)
    if vim.bo[ev.buf].buftype ~= '' then
      return
    end
    lint.try_lint(nil, {
      cwd = vim.fs.root(ev.buf, { lint_configs, '.git' }) or vim.fn.getcwd(),
      filter = function(linter)
        return type(linter.cmd) ~= 'string' or vim.fn.executable(linter.cmd) == 1
      end,
    })
  end,
})

-- Code action hint: a bulb at the end of the cursor line when a server has
-- code actions for it (Space c a lists them). One request per pause
-- ('updatetime'), only to servers that offer code actions.
local hint_ns = vim.api.nvim_create_namespace('code-action-hint')
local cancel_hint -- cancels the request in flight
local function clear_hint(buf)
  if cancel_hint then
    cancel_hint()
    cancel_hint = nil
  end
  if vim.api.nvim_buf_is_valid(buf) then
    vim.api.nvim_buf_clear_namespace(buf, hint_ns, 0, -1)
  end
end
vim.api.nvim_create_autocmd({ 'CursorMoved', 'InsertEnter', 'BufLeave' }, {
  callback = function(ev)
    clear_hint(ev.buf)
  end,
})
vim.api.nvim_create_autocmd('CursorHold', {
  callback = function(ev)
    local buf, win = ev.buf, vim.api.nvim_get_current_win()
    clear_hint(buf) -- a pause without a move asks again
    if #vim.lsp.get_clients({ bufnr = buf, method = 'textDocument/codeAction' }) == 0 then
      return
    end
    local cursor, tick = vim.api.nvim_win_get_cursor(win), vim.b[buf].changedtick
    local lnum = cursor[1] - 1
    -- the line's diagnostics from language servers: quick fixes depend on them
    local diagnostics = {}
    for _, d in ipairs(vim.diagnostic.get(buf, { lnum = lnum })) do
      if type(d.user_data) == 'table' and d.user_data.lsp then
        table.insert(diagnostics, d.user_data.lsp)
      end
    end
    local cancel
    cancel = vim.lsp.buf_request_all(buf, 'textDocument/codeAction', function(client)
      local params = vim.lsp.util.make_range_params(win, client.offset_encoding)
      return vim.tbl_extend('force', params, {
        context = { diagnostics = diagnostics, triggerKind = vim.lsp.protocol.CodeActionTriggerKind.Automatic },
      })
    end, function(results)
      if cancel_hint ~= cancel then
        return -- cancelled (its answer still comes) or a newer request replaced it
      end
      cancel_hint = nil
      local now = vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_cursor(win)
      -- the cursor moved or the text changed meanwhile: the answer is stale
      if
        not now
        or vim.api.nvim_win_get_buf(win) ~= buf
        or now[1] ~= cursor[1]
        or now[2] ~= cursor[2]
        or vim.b[buf].changedtick ~= tick
      then
        return
      end
      local found = false
      for client_id, r in pairs(results) do
        if r.err then
          vim.lsp.log.warn('code action hint: client', client_id, r.err)
        elseif type(r.result) == 'table' and #r.result > 0 then
          found = true
        end
      end
      if found then
        vim.api.nvim_buf_set_extmark(buf, hint_ns, lnum, 0, { virt_text = { { '󰌵', 'DiagnosticWarn' } } })
      end
    end)
    cancel_hint = cancel
  end,
})

-- Debugging: nvim-dap with nvim-dap-view (opens with a session, stays after
-- it; values of variables inline). F5 builds the project and starts it
-- under the debugger: Rust with cargo and lldb-dap, C# with dotnet and
-- netcoredbg. The debuggers come from the project's dev shell (`lldb`,
-- `netcoredbg`), like the language servers. More configurations:
-- .vscode/launch.json, or require('dap').configurations.<filetype> in .nvim.lua.
local dap = require('dap')
require('dap-view').setup({
  auto_toggle = 'open', -- stays after the program ended, with its output; Space dv hides it
  winbar = {
    sections = { 'scopes', 'watches', 'breakpoints', 'threads', 'exceptions', 'repl' },
    default_section = 'scopes',
  },
  virtual_text = { enabled = true },
})
-- the REPL tab with the program's output once it ended
dap.listeners.after.event_terminated['config'] = function()
  local win = vim.api.nvim_get_current_win()
  require('dap-view').jump_to_view('repl')
  if vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_set_current_win(win) -- back in the code, F5 starts it again
  end
end
vim.fn.sign_define('DapBreakpoint', { text = '●', texthl = 'DiagnosticError' })
vim.fn.sign_define('DapBreakpointCondition', { text = '◆', texthl = 'DiagnosticError' })
vim.fn.sign_define('DapBreakpointRejected', { text = '○', texthl = 'DiagnosticWarn' })
vim.fn.sign_define('DapStopped', { text = '▶', texthl = 'DiagnosticWarn', linehl = 'Visual' })

-- Runs `cmd` in the project (inside nvim-dap's coroutine, so the editor stays
-- responsive) and returns the program it built, one of programs(stdout);
-- asks when there are several, dap.ABORT when the build fails or a tool is
-- missing.
local function build(cmd, programs, debugger)
  for _, tool in ipairs({ cmd[1], debugger }) do
    if vim.fn.executable(tool) == 0 then
      vim.notify(tool .. " is not on PATH: add it to the project's dev shell (flake.nix)", vim.log.levels.ERROR)
      return dap.ABORT
    end
  end
  local co = coroutine.running()
  vim.notify(table.concat(cmd, ' '))
  vim.system(cmd, { text = true }, function(r)
    vim.schedule(function()
      coroutine.resume(co, r)
    end)
  end)
  local r = coroutine.yield()
  if r.code ~= 0 then
    -- cargo's errors are on stderr (stdout: JSON), dotnet's on stdout
    local out = vim.split(vim.trim(r.stderr ~= '' and r.stderr or r.stdout), '\n')
    vim.notify(
      table.concat(cmd, ' ') .. ' failed:\n' .. table.concat(vim.list_slice(out, math.max(1, #out - 20)), '\n'),
      vim.log.levels.ERROR
    )
    return dap.ABORT
  end
  local found = programs(r.stdout)
  if #found == 0 then
    vim.notify(table.concat(cmd, ' ') .. ' built no program', vim.log.levels.ERROR)
    return dap.ABORT
  end
  return require('dap.ui').pick_if_many(found, 'Program:', function(p)
    return vim.fn.fnamemodify(p, ':~:.')
  end) or dap.ABORT
end

-- cargo's JSON messages: the executables it built
local function cargo_programs(out)
  local found = {}
  for line in vim.gsplit(out, '\n', { trimempty = true }) do
    local ok, msg = pcall(vim.json.decode, line)
    if ok and type(msg) == 'table' and msg.reason == 'compiler-artifact' and type(msg.executable) == 'string' then
      table.insert(found, msg.executable)
    end
  end
  return found
end

-- dotnet build's "Project -> /path/Project.dll" lines
local function dotnet_programs(out)
  local found = {}
  for line in vim.gsplit(out, '\n', { trimempty = true }) do
    local dll = line:match('%->%s+(/.+%.dll)%s*$')
    -- a program has a runtimeconfig.json next to it, a class library doesn't
    if dll and vim.uv.fs_stat((dll:gsub('%.dll$', '.runtimeconfig.json'))) then
      table.insert(found, dll)
    end
  end
  return found
end

-- Both write the program's output to the REPL tab (no terminal: lldb would
-- stop on every SIGWINCH of it), so a program can't read input yet.
dap.adapters.lldb = { type = 'executable', command = 'lldb-dap', name = 'lldb' }
-- launch.json entries that need VS Code (its tasks, its SSH transport, e.g.
-- the ones `winvm vscode setup` writes) would start without that here: skip them
local launch_json = dap.providers.configs['dap.launch.json']
dap.providers.configs['dap.launch.json'] = function(bufnr)
  return vim.tbl_filter(function(c)
    return not (c.preLaunchTask or c.pipeTransport)
  end, launch_json(bufnr))
end
dap.adapters.coreclr = { type = 'executable', command = 'netcoredbg', args = { '--interpreter=vscode' } }
dap.configurations.rust = {
  {
    name = 'Build and debug',
    type = 'lldb',
    request = 'launch',
    cwd = '${workspaceFolder}',
    program = function()
      return build({ 'cargo', 'build', '--message-format=json-render-diagnostics' }, cargo_programs, 'lldb-dap')
    end,
  },
  {
    name = 'Build and debug the tests',
    type = 'lldb',
    request = 'launch',
    cwd = '${workspaceFolder}',
    program = function()
      return build(
        { 'cargo', 'test', '--no-run', '--message-format=json-render-diagnostics' },
        cargo_programs,
        'lldb-dap'
      )
    end,
  },
}
dap.configurations.cs = {
  {
    name = 'Build and debug',
    type = 'coreclr',
    request = 'launch',
    cwd = '${workspaceFolder}',
    program = function()
      -- -tl:off: the classic logger, whose "->" lines name the built files
      return build({ 'dotnet', 'build', '-nologo', '-tl:off' }, dotnet_programs, 'netcoredbg')
    end,
  },
}

-- Keys as in Visual Studio, and under Space d (which-key lists them).
-- Terminals send Shift-F5 / Shift-F11 as F17 / F23 too.
local function debug_keys(keys, fn, desc)
  for _, key in ipairs(keys) do
    map('n', key, fn, { desc = desc })
  end
end
require('which-key').add({ { '<leader>d', group = 'Debug' } })
debug_keys({ '<F5>', '<leader>dc' }, dap.continue, 'Debug: start / continue')
debug_keys({ '<S-F5>', '<F17>', '<leader>dq' }, dap.terminate, 'Debug: stop')
debug_keys({ '<F9>', '<leader>db' }, dap.toggle_breakpoint, 'Debug: breakpoint')
debug_keys({ '<leader>dB' }, function()
  vim.ui.input({ prompt = 'Stop when: ' }, function(cond)
    if cond and cond ~= '' then
      dap.set_breakpoint(cond)
    end
  end)
end, 'Debug: breakpoint with a condition')
debug_keys({ '<F10>', '<leader>dn' }, dap.step_over, 'Debug: next line (step over)')
debug_keys({ '<F11>', '<leader>di' }, dap.step_into, 'Debug: step into')
debug_keys({ '<S-F11>', '<F23>', '<leader>do' }, dap.step_out, 'Debug: step out')
debug_keys({ '<leader>dr' }, dap.run_to_cursor, 'Debug: run to the cursor')
debug_keys({ '<leader>dl' }, dap.run_last, 'Debug: run the last again')
debug_keys({ '<leader>dv' }, '<cmd>DapViewToggle<cr>', 'Debug: show / hide the panel')
debug_keys({ '<leader>dw' }, '<cmd>DapViewWatch<cr>', 'Debug: watch the word')

-- Rust: rustaceanvim starts rust-analyzer (in place of nvim-lspconfig's
-- rust_analyzer) with the client commands its code lenses (Run, Debug) and
-- Space r need. A project's .nvim.lua configures it with
-- vim.lsp.config('rust-analyzer', ...) or nvim-lspconfig's name rust_analyzer,
-- whose settings are merged in when it starts; rustaceanvim picks clippy for
-- `check` when cargo-clippy is on PATH. Debugging stays with lldb-dap and the
-- F5 configurations above: none are added from rust-analyzer's targets.
vim.g.rustaceanvim = {
  tools = { test_executor = 'neotest' }, -- test lenses and :RustLsp testables
  server = {
    settings = function(root, settings)
      local bridged = vim.lsp.config.rust_analyzer
      settings = vim.tbl_deep_extend('force', bridged and bridged.settings or {}, settings)
      return require('rustaceanvim.config.server').load_rust_analyzer_settings(root, { default_settings = settings })
    end,
  },
  dap = {
    adapter = dap.adapters.lldb, -- not codelldb, not from mason
    -- no console = 'integratedTerminal' (lldb would stop on its SIGWINCH)
    configuration = { name = 'Rust (rust-analyzer)', type = 'lldb', request = 'launch' },
    autoload_configurations = false, -- it would cargo build each target for F5's list
  },
}

-- Cargo.toml (crates.nvim): versions inline, fetched from crates.io (offline
-- they stay at "Loading"); completion and K through its in-process language
-- server, which blink.cmp's LSP source reads.
local crates = require('crates')
crates.setup({
  lsp = {
    enabled = true,
    completion = true,
    hover = true,
    actions = true,
    on_attach = function(_, buf)
      require('which-key').add({ { '<leader>r', group = 'Rust', buffer = buf } })
      map('n', '<leader>ru', crates.update_crate, { buffer = buf, desc = 'Update the crate (newest in its range)' })
      map('n', '<leader>rU', crates.upgrade_crate, { buffer = buf, desc = 'Upgrade the crate (newest version)' })
      map('n', '<leader>rv', crates.show_versions_popup, { buffer = buf, desc = 'Versions of the crate' })
    end,
  },
})

-- C# (easy-dotnet.nvim): a test runner and the dotnet commands of a
-- solution, through its server EasyDotnet (pkgs/easydotnet, on nvim's PATH;
-- it runs on the dev shell's dotnet). Nix cut out its self-install
-- (default.nix). roslyn_ls (above) stays the C# language server: easy-dotnet's
-- own Roslyn client is off, and so is its .csproj server. Tests run through
-- neotest too (Space t, below); Space n t opens its runner window.
require('easy-dotnet').setup({
  lsp = { enabled = false, suggest_updates = false },
  projx_lsp = { enabled = false },
  -- would fill an empty .cs file with a namespace and a class (or a class
  -- made from JSON in the clipboard): nothing is written that you didn't type
  auto_bootstrap_namespace = { enabled = false },
  picker = 'fzf',
  test_runner = {
    -- the server starts at first use: by then direnv has loaded the dev shell
    auto_start_testrunner = false,
    neotest_integration = true, -- no signs and keys of its own in the code
    -- in its window, without Space: Space d and Space g are groups here
    mappings = {
      run = { lhs = 'r' },
      run_all = { lhs = 'R' },
      debug_test = { lhs = 'd' },
      go_to_file = { lhs = 'gf' },
      peek_stacktrace = { lhs = 'p' },
      get_build_errors = { lhs = 'e' },
    },
  },
})
-- its F5 entry (a launch profile through its server) would make F5 ask every
-- time; its debug adapter, which the runner's d uses, stays
dap.configurations.cs = vim.tbl_filter(function(c)
  return c.name ~= 'easy-dotnet'
end, dap.configurations.cs)
local function dotnet_keys(ev)
  require('which-key').add({ { '<leader>n', group = '.NET', buffer = ev.buf } })
  for key, cmd in pairs({
    t = { 'testrunner', 'Test runner' },
    r = { 'run', 'Run a project' },
    a = { 'add package', 'Add a NuGet package' },
    s = { 'secrets', 'User secrets' },
    n = { '', 'Every :Dotnet command' },
  }) do
    map('n', '<leader>n' .. key, '<cmd>Dotnet ' .. cmd[1] .. '<cr>', { buffer = ev.buf, desc = cmd[2] })
  end
end
vim.api.nvim_create_autocmd('FileType', { pattern = { 'cs', 'fsharp', 'razor' }, callback = dotnet_keys })
vim.api.nvim_create_autocmd(
  'BufEnter',
  { pattern = { '*.csproj', '*.fsproj', '*.sln', '*.slnx' }, callback = dotnet_keys }
)

-- Tests (neotest), one adapter per language: Rust's comes from rustaceanvim
-- (rust-analyzer finds the tests), C#'s from easy-dotnet (its server finds
-- them). After vim.g.rustaceanvim and nvim-dap: loading the adapter reads both.
local neotest = require('neotest')
neotest.setup({ adapters = { require('rustaceanvim.neotest'), require('easy-dotnet.neotest') } })
require('which-key').add({ { '<leader>t', group = 'Tests' } })
local function tests(key, fn, desc)
  map('n', '<leader>t' .. key, fn, { desc = desc })
end
tests('r', function()
  neotest.run.run()
end, 'Run the nearest test')
tests('f', function()
  neotest.run.run(vim.fn.expand('%:p'))
end, 'Run the tests of the file')
tests('a', function()
  neotest.run.run({ suite = true })
end, 'Run all tests')
tests('d', function()
  neotest.run.run({ strategy = 'dap' })
end, 'Debug the nearest test')
tests('q', function()
  neotest.run.stop()
end, 'Stop the tests')
tests('s', function()
  neotest.summary.toggle()
end, 'Summary: all tests')
tests('o', function()
  neotest.output.open({ enter = true })
end, 'Output of the nearest test')
tests('p', function()
  neotest.output_panel.toggle()
end, 'Output panel')

-- Tasks. Space m b builds the project without blocking and puts the errors
-- into the quickfix list (opened only when the build fails); Space m c runs
-- the project's check in a terminal split (long output, colours, the tools'
-- own formats); Space m s stops either. A project sets the shell commands in
-- .nvim.lua: vim.g.build_cmd, vim.g.check_cmd and the build's errorformat
-- vim.g.build_efm (vim.b.* wins). Else the nearest marker above the file picks
-- them (in one directory the first in this list), with the errorformat of
-- Neovim's :compiler for it (else the global 'errorformat').
local projects = {
  { 'Cargo.toml', build = 'cargo build', check = 'cargo test', compiler = 'cargo' },
  {
    function(name)
      return name:match('%.slnx?$') ~= nil or name:match('%.csproj$') ~= nil
    end,
    -- the classic logger (-tl:off), each error once (NoSummary)
    build = 'dotnet build -nologo -tl:off -consoleloggerparameters:NoSummary',
    check = 'dotnet test',
    compiler = 'dotnet',
  },
  -- before flake.nix: a flake next to a Makefile is often only its dev shell
  { 'Makefile', build = 'make', check = 'make check' },
  { 'flake.nix', build = 'nix build', check = 'nix flake check' },
}

-- the current file, or the working directory in a terminal, quickfix, ...
local function here()
  return vim.bo.buftype == '' and vim.api.nvim_buf_get_name(0) ~= '' and 0 or vim.fn.getcwd()
end

-- the command for kind ('build' or 'check'), the directory to run it in, the project
local function project(kind)
  local root = vim.fs.root(here(), function(name)
    return vim.iter(projects):any(function(p)
      return type(p[1]) == 'function' and p[1](name) or p[1] == name
    end)
  end)
  local found = root and vim.iter(projects):find(function(p)
    return vim.fs.root(here(), p[1]) == root
  end)
  if found and found.compiler == 'cargo' and vim.fn.executable('cargo') == 1 then
    -- cargo prints paths relative to its workspace's root
    local r = vim
      .system({ 'cargo', 'locate-project', '--workspace', '--message-format', 'plain' }, { cwd = root })
      :wait()
    if r.code == 0 then
      root = vim.fs.dirname(vim.trim(r.stdout))
    end
  end
  return vim.b[kind .. '_cmd'] or vim.g[kind .. '_cmd'] or (found and found[kind]), root or vim.fn.getcwd(), found
end

-- the errorformat :compiler name sets (in a scratch buffer: the file's own stays)
local function compiler_efm(name)
  local buf, efm = vim.api.nvim_create_buf(false, true), nil
  vim.api.nvim_buf_call(buf, function()
    vim.cmd.compiler(name)
    efm = vim.bo.errorformat
  end)
  vim.api.nvim_buf_delete(buf, { force = true })
  return efm
end

local build -- the running build (vim.system), in its own process group
local function stop_build()
  if build then
    vim.uv.kill(-build.pid, 'sigterm') -- the group: sh, cargo, rustc
    build = nil
    return true
  end
  return false
end
vim.api.nvim_create_autocmd('VimLeavePre', { callback = stop_build })

local function run_build()
  local cmd, root, p = project('build')
  if not cmd then
    vim.notify('Nothing to build here: set vim.g.build_cmd in .nvim.lua', vim.log.levels.WARN)
    return
  end
  stop_build() -- building again replaces a running build
  local efm = vim.b.build_efm
    or vim.g.build_efm
    or (p and p.compiler and compiler_efm(p.compiler))
    or vim.go.errorformat
  local start = vim.uv.hrtime()
  vim.notify('Building: ' .. cmd)
  local proc
  -- one stream in the order it was written (cargo's errors are on stderr, dotnet's on stdout)
  local opts = { cwd = root, text = true, detach = true, env = { CARGO_TERM_COLOR = 'never' } }
  proc = vim.system({ 'sh', '-c', 'exec 2>&1\n' .. cmd }, opts, function(r)
    vim.schedule(function()
      vim.api.nvim_exec_autocmds('User', { pattern = 'BuildFinished' })
      if build ~= proc then
        return -- stopped, or a newer build replaced it
      end
      build = nil
      local lines = vim.split(r.stdout or '', '\n', { trimempty = true })
      -- relative paths in the output are relative to root, not Neovim's directory
      local entering = vim.list_extend({ 'nvim-build: entering ' .. root }, lines)
      vim.fn.setqflist({}, ' ', { title = cmd, lines = entering, efm = '%Dnvim-build: entering %f,' .. efm })
      local secs = (vim.uv.hrtime() - start) / 1e9
      if r.code ~= 0 and not vim.iter(vim.fn.getqflist()):any(function(e)
        return e.bufnr > 0
      end) then
        -- no error at a position (dotnet restore, MSBuild, a missing tool): the output as it is
        vim.fn.setqflist({}, 'r', { title = cmd, lines = lines, efm = '%+G%.%#' })
      end
      if r.code == 0 then
        vim.cmd.cclose()
        vim.notify(('Build succeeded in %.1f s'):format(secs))
      else
        vim.cmd('botright copen | wincmd p')
        vim.notify(('Build failed in %.1f s (exit %d)'):format(secs, r.code), vim.log.levels.ERROR)
      end
    end)
  end)
  build = proc
end

local check_buf -- the check's terminal; running it again replaces it
local check_stopped -- the check_buf Space m s stopped
local function run_check()
  local cmd, root = project('check')
  if not cmd then
    vim.notify('No check here: set vim.g.check_cmd in .nvim.lua', vim.log.levels.WARN)
    return
  end
  if check_buf and vim.api.nvim_buf_is_valid(check_buf) then
    vim.api.nvim_buf_delete(check_buf, { force = true }) -- stops its job
  end
  local win, buf = vim.api.nvim_get_current_win(), vim.api.nvim_create_buf(false, true)
  check_buf = buf
  vim.api.nvim_open_win(buf, true, { split = 'below', win = -1, height = math.floor(vim.o.lines * 0.3) })
  local start = vim.uv.hrtime()
  vim.fn.jobstart({ 'sh', '-c', cmd }, {
    term = true,
    cwd = root,
    on_exit = function(_, code)
      if check_buf == buf then
        local secs = (vim.uv.hrtime() - start) / 1e9
        if check_stopped == buf then
          vim.notify('Check stopped', vim.log.levels.WARN)
        elseif code == 0 then
          vim.notify(('Check passed in %.1f s'):format(secs))
        else
          vim.notify(('Check failed in %.1f s (exit %d)'):format(secs, code), vim.log.levels.ERROR)
        end
      end
    end,
  })
  vim.cmd.normal({ 'G', bang = true }) -- the cursor on the last line: the split follows the output
  vim.api.nvim_set_current_win(win)
end

-- One terminal for all tabs, a bottom split; toggling hides it, its shell
-- keeps running. It starts in the project (the nearest .git or flake.nix)
-- with Neovim's environment (direnv's included); after its shell exited the
-- next toggle starts a new one.
local term = {} -- buf, and prev: the window it was opened from
local function toggle_term()
  local win = term.buf
    and vim.iter(vim.api.nvim_tabpage_list_wins(0)):find(function(w)
      return vim.api.nvim_win_get_buf(w) == term.buf
    end)
  if win then
    local inside = win == vim.api.nvim_get_current_win()
    local splits = vim.tbl_filter(function(w)
      return vim.api.nvim_win_get_config(w).relative == ''
    end, vim.api.nvim_tabpage_list_wins(0))
    if #splits == 1 then
      -- the last window can't close: the buffer used last takes its place
      local bufs = vim.fn.getbufinfo({ buflisted = 1 })
      table.sort(bufs, function(a, b)
        return a.lastused > b.lastused
      end)
      if bufs[1] then
        vim.api.nvim_win_set_buf(win, bufs[1].bufnr)
      else
        vim.api.nvim_win_call(win, vim.cmd.enew)
      end
      return
    end
    vim.api.nvim_win_hide(win)
    if inside and vim.api.nvim_win_is_valid(term.prev) then
      vim.api.nvim_set_current_win(term.prev)
    end
    return
  end
  local alive = term.buf
    and vim.api.nvim_buf_is_valid(term.buf)
    and vim.fn.jobwait({ vim.bo[term.buf].channel }, 0)[1] == -1
  local root = vim.fs.root(here(), { { '.git', 'flake.nix' } }) or vim.fn.getcwd()
  term.prev = vim.api.nvim_get_current_win()
  if not alive then
    if term.buf and vim.api.nvim_buf_is_valid(term.buf) then
      vim.api.nvim_buf_delete(term.buf, { force = true })
    end
    term.buf = vim.api.nvim_create_buf(false, true)
  end
  vim.api.nvim_open_win(term.buf, true, { split = 'below', win = -1, height = math.floor(vim.o.lines * 0.3) })
  if not alive then
    -- argv = 'shell': Neovim closes it when the shell exits without an error
    vim.fn.jobstart({ vim.o.shell }, { term = true, cwd = root })
    for _, key in ipairs({ '<C-/>', '<C-_>' }) do
      map('t', key, toggle_term, { buffer = term.buf, desc = 'Hide the terminal' })
    end
  end
  vim.cmd.startinsert()
end

require('which-key').add({ { '<leader>m', group = 'Make: build, check, terminal' } })
map('n', '<leader>mb', run_build, { desc = 'Build (errors in the quickfix list)' })
map('n', '<leader>mc', run_check, { desc = 'Check the project (in a terminal)' })
map('n', '<leader>ms', function()
  local stopped = stop_build()
  if stopped then
    vim.notify('Build stopped', vim.log.levels.WARN)
  end
  if check_buf and vim.api.nvim_buf_is_valid(check_buf) and vim.fn.jobstop(vim.bo[check_buf].channel) == 1 then
    check_stopped, stopped = check_buf, true
  end
  if not stopped then
    vim.notify('Nothing runs')
  end
end, { desc = 'Stop the build and the check' })
map('n', '<leader>mt', toggle_term, { desc = 'Terminal (show / hide)' })
-- terminals send Ctrl-/ as Ctrl-_ (Neovim sees <C-/> with the kitty keyboard protocol)
for _, key in ipairs({ '<C-/>', '<C-_>' }) do
  map('n', key, toggle_term, { desc = 'Terminal (show / hide)' })
end
