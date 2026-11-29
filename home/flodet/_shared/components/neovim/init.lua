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
-- Project config: .nvim.lua in the working directory and its parents, only
-- after `:trust` (Neovim asks on first sight and after every change).
o.exrc = true

vim.diagnostic.config({
  severity_sort = true,
  virtual_text = { current_line = true },
  float = { border = 'rounded', source = true },
})

-- UI and editing helpers
require('mini.icons').setup()
MiniIcons.mock_nvim_web_devicons()
require('mini.statusline').setup()
require('mini.pairs').setup()
require('mini.surround').setup()
require('mini.ai').setup()
require('gitsigns').setup()
require('which-key').setup({ preset = 'helix' })

local fzf = require('fzf-lua')
fzf.setup({})
local map = vim.keymap.set
map('n', '<leader>ff', fzf.files, { desc = 'Find files' })
map('n', '<leader>fg', fzf.live_grep, { desc = 'Grep' })
map('n', '<leader>fb', fzf.buffers, { desc = 'Buffers' })
map('n', '<leader>fh', fzf.helptags, { desc = 'Help' })
map('n', '<leader>fr', fzf.resume, { desc = 'Resume last picker' })
map('n', '<leader>fd', fzf.diagnostics_workspace, { desc = 'Diagnostics' })
map('n', '<leader>fs', fzf.lsp_live_workspace_symbols, { desc = 'Workspace symbols' })
map('n', '<leader>e', vim.diagnostic.open_float, { desc = 'Line diagnostics' })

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

-- Completion
require('blink.cmp').setup({
  keymap = { preset = 'default' }, -- <C-y> accept, <C-space> open, <C-n>/<C-p> move
  completion = { documentation = { auto_show = true } },
  signature = { enabled = true },
})
vim.lsp.config('*', { capabilities = require('blink.cmp').get_lsp_capabilities() })

-- Language servers. Definitions come from nvim-lspconfig; a server is enabled
-- once its binary is on PATH, so adding it to a dev shell is all a project
-- needs. Neovim's defaults: K hover, grn rename, gra code action,
-- grr references, gri implementation, gO symbols, [d ]d diagnostics.
local servers = {
  nixd = 'nixd',
  lua_ls = 'lua-language-server',
  bashls = 'bash-language-server',
  rust_analyzer = 'rust-analyzer',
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
}

vim.lsp.config('nixd', { settings = { nixd = { formatting = { command = { 'nixfmt' } } } } })
vim.lsp.config('lua_ls', {
  settings = {
    Lua = {
      runtime = { version = 'LuaJIT' },
      workspace = { library = { vim.env.VIMRUNTIME }, checkThirdParty = false },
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

-- Format on save is per project: `vim.g.format_on_save = true` in .nvim.lua.
vim.api.nvim_create_autocmd('LspAttach', {
  callback = function(ev)
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if not client then
      return
    end
    local opts = function(desc)
      return { buffer = ev.buf, desc = desc }
    end
    map('n', 'gd', vim.lsp.buf.definition, opts('Go to definition'))
    map('n', 'gD', vim.lsp.buf.declaration, opts('Go to declaration'))
    map({ 'n', 'x' }, '<leader>cf', function()
      vim.lsp.buf.format({ async = true })
    end, opts('Format'))
    map('n', '<leader>ch', function()
      vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = ev.buf }), { bufnr = ev.buf })
    end, opts('Toggle inlay hints'))
    if client:supports_method('textDocument/formatting') then
      vim.api.nvim_create_autocmd('BufWritePre', {
        buffer = ev.buf,
        group = vim.api.nvim_create_augroup('format-on-save-' .. ev.buf, { clear = true }),
        callback = function()
          if vim.g.format_on_save then
            vim.lsp.buf.format({ bufnr = ev.buf, timeout_ms = 2000 })
          end
        end,
      })
    end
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
