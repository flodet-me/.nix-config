# The cheat sheets and debugging (flake check `neovim`): Neovim with the
# home-manager config in tmux, driven by keys, its state read over --listen.
# Args: NVIM INIT_LUA RUST_ANALYZER_DIR (a bin directory, on PATH only in the
# Rust project). HOME and XDG_* point at a scratch home with the plugins.
set -euo pipefail
nvim=$1 init=$2 ra=$3
sock=$PWD/nvim.sock tsock=$PWD/tmux.sock
tm() { tmux -S "$tsock" -f /dev/null "$@"; }
ex() { timeout 2 "$nvim" --server "$sock" --remote-expr "$1"; }
# the start sheet (start.txt): virtual lines in the empty buffer
marks='luaeval("#vim.api.nvim_buf_get_extmarks(0, vim.api.nvim_create_namespace([[cheatsheet]]), 0, -1, {})")'
# until [ "$(ex EXPR)" = WANT ], for $wait seconds (10)
want() {
  local until=$((SECONDS + ${wait:-10}))
  while [ "$SECONDS" -lt "$until" ]; do
    [ "$(ex "$1" 2>/dev/null)" = "$2" ] && return 0
    sleep 0.1
  done
  echo "FAIL: $3: $1 is $(ex "$1" 2>&1), not $2" >&2
  tm capture-pane -p >&2 || true
  exit 1
}
screen() {
  for _ in $(seq 50); do
    tm capture-pane -p | grep -q "$1" && return 0
    sleep 0.1
  done
  echo "FAIL: $2" >&2
  tm capture-pane -p >&2
  exit 1
}

# one tmux server for all sessions: otherwise the next session can race the
# server's exit after the last one ended ("server exited unexpectedly")
tm start-server \; set-option -s exit-empty off
trap 'tm kill-server 2>/dev/null || true' EXIT

tm new-session -d -x 120 -y 40 "$nvim" --listen "$sock" -u "$init"
want "$marks" 1 "a start without files shows the cheat sheet"
screen 'Welcome to Neovim' "it is on the screen"
! tm capture-pane -p | grep -q 'NVIM v' || {
  echo "FAIL: Neovim's intro is still shown" >&2
  exit 1
}
want 'line("$") . getline(1)' 1 "the buffer stays empty"
tm send-keys i hello Escape
want "$marks" 0 "typing removes it"
want 'getline(1)' hello "and types as usual"
tm send-keys ' ?'
want '&filetype' cheatsheet "Space ? opens it as a page"
screen 'Neovim keys' "the page shows the longer one"
tm send-keys q
want 'getline(1)' hello "q goes back to the buffer"
tm send-keys ' fe'
want '&filetype' minifiles "Space fe opens the file explorer"
tm send-keys q
want '&filetype' '' "q closes it"
ex 'execute("qa!")' >/dev/null 2>&1 || true

# with a file: no cheat sheet
echo text >file.txt
tm new-session -d -s file -x 120 -y 40 "$nvim" --listen "$sock.2" -u "$init" file.txt
sock=$sock.2
want 'getline(1)' text "the file is open"
want "$marks" 0 "no cheat sheet with a file"
ex 'execute("qa!")' >/dev/null 2>&1 || true

# floating windows (treesitter-context's sticky header is one)
floats='luaeval("#vim.tbl_filter(function(w) return vim.api.nvim_win_get_config(w).relative ~= [[]] end, vim.api.nvim_list_wins())")'
# windows with dropbar's breadcrumbs
bars='luaeval("#vim.tbl_filter(function(w) return vim.wo[w].winbar:find([[dropbar]], 1, true) ~= nil end, vim.api.nvim_list_wins())")'

# the start sheet in an 80x24 terminal: all of it, no breadcrumbs or sticky header
tm new-session -d -s small -x 80 -y 24 "$nvim" --listen "$sock.s" -u "$init"
sock=$sock.s
want "$marks" 1 "the cheat sheet at 80x24"
screen 'Welcome to Neovim' "its first line is on the screen"
screen ':Tutor' "and its last"
want '&winbar' '' "no breadcrumbs on the start sheet"
want "$floats" 0 "no sticky header on the start sheet"
ex 'execute("qa!")' >/dev/null 2>&1 || true
sock=${sock%.s}

# Git: neogit (status, stage, commit, popups), codediff.nvim (its diff view,
# a file's history, a merge conflict); offline, nothing downloaded
mkdir g
git -C g init -q -b main
# as the user's gitconfig (home/flodet/_shared/components/git), unsigned
for kv in user.name=t user.email=t@t commit.gpgSign=false commit.verbose=true merge.conflictStyle=zdiff3; do
  git -C g config "${kv%%=*}" "${kv#*=}"
done
printf 'one\ntwo\nthree\n' >g/a.txt
git -C g add a.txt
git -C g commit -qm init
printf 'one\nTWO\nthree\n' >g/a.txt
echo new >g/new.txt
record='lua _G.notes = {}; local n = vim.notify; vim.notify = function(m, l, ...) table.insert(_G.notes, { m, l or 0 }); return n(m, l, ...) end'
tm new-session -d -s git -c "$PWD/g" -x 120 -y 40 "$nvim" --listen "$sock.g" --cmd "$record" -u "$init" a.txt
sock=$sock.g
want 'getline(2)' TWO "the modified file is open"
# whether the current buffer has the text $1 (neogit draws asynchronously)
has() {
  echo "luaeval(\"table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), [[|]]):find([[$1]], 1, true) ~= nil\")"
}
# the codediff view in the current tab: explorer, history, or none
panel='luaeval("require([[codediff.ui.lifecycle]]).get_panel_name(vim.api.nvim_get_current_tabpage()) or [[none]]")'
tm send-keys ' gg'
want '&filetype' NeogitStatus "Space g g opens neogit's status"
want "$(has new.txt)" true "it lists the untracked file"
want "$(has 'modified   a.txt')" true "and the modified one"
tm send-keys /new.txt Enter
want 'getline(".")' new.txt "the cursor on the untracked file"
tm send-keys s
want 'trim(system("git diff --cached --name-only"))' new.txt "s stages it"
tm send-keys c
want 'bufname()' NeogitCommitPopup "c opens the commit popup"
tm send-keys c
want '&filetype' gitcommit "c there opens the message in a buffer"
want 'mode()' i "in Insert mode"
tm send-keys 'add new' Escape ':wq' Enter
want 'trim(system("git log -1 --format=%s"))' 'add new' "writing and closing it commits"
want 'trim(system("git status --porcelain"))' 'M a.txt' "the new file only"
want '&filetype' NeogitStatus "back in the status"
want "$(has 'add new')" true "which shows the commit"
# neogit's diff (d d on a file) opens in codediff.nvim, not vim's diff mode
tm send-keys '/modified   a.txt' Enter
want 'getline(".")' 'modified   a.txt' "the cursor on the modified file"
tm send-keys d
want 'bufname()' NeogitDiffPopup "d opens the diff popup"
tm send-keys d
want "$panel" explorer "d there opens codediff with the changed files"
# the tab's windows: the file list, the file at HEAD (codediff://), the file, codediff's marks
tabwins='luaeval("vim.iter(vim.api.nvim_tabpage_list_wins(0)):map(function(w) local b = vim.api.nvim_win_get_buf(w); return (vim.bo[b].filetype == [[codediff-explorer]] and [[list]] or vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), [[:t]])) .. (vim.api.nvim_buf_get_name(b):find([[^codediff://]]) and [[@rev]] or [[]]) .. (#vim.api.nvim_buf_get_extmarks(b, vim.api.nvim_create_namespace([[codediff-highlight]]), 0, -1, {}) > 0 and [[+]] or [[]]) end):join([[ ]])")'
want "$tabwins" 'list a.txt@rev+ a.txt+' "the file at HEAD and now, side by side, the change marked"
tm send-keys q
want "$panel" none "q closes it"
want '&filetype' NeogitStatus "back in the status"
tm send-keys q
want 'expand("%:t")' a.txt "q closes neogit"
for k in c:Commit l:Log b:Branch; do
  tm send-keys " g${k%%:*}"
  want 'bufname()' "Neogit${k#*:}Popup" "Space g ${k%%:*} opens neogit's ${k#*:} popup"
  tm send-keys q
  want 'expand("%:t")' a.txt "q closes it"
done
hs='maparg("<Space>hs", "n", 0, 1)->get("desc", "")'
want "$hs" 'Stage the change' "gitsigns' Space h s in the file"
tm send-keys ' gd'
want "$panel" explorer "Space g d opens the changes in codediff"
want "$tabwins" 'list a.txt@rev+ a.txt+' "the first file side by side" # before q: it loads asynchronously
tm send-keys q
want "$panel" none "q closes them"
want "$hs" 'Stage the change' "gitsigns' Space h s is back"
tm send-keys ' gh'
want "$panel" history "Space g h opens the file's history"
screen 'File History: a.txt' "with its commits"
# a.txt's one commit (init) added it: one pane, the file at that commit
want 'luaeval("vim.iter(vim.api.nvim_tabpage_list_wins(0)):any(function(w) local b = vim.api.nvim_win_get_buf(w); return vim.api.nvim_buf_get_name(b):find([[^codediff://]]) ~= nil and vim.api.nvim_buf_get_lines(b, 1, 2, false)[1] == [[two]] end)")' \
  true "the file as its commit added it"
tm send-keys q
want "$panel" none "q closes it"
want 'expand("%:t")' a.txt "back in the file"
# a merge conflict: s in neogit opens codediff's 3-way view; take ours, :w the
# result, q, and neogit stages the file
git -C g commit -qam ours
git -C g switch -qc other HEAD~1
printf 'one\ndeux\nthree\n' >g/a.txt
git -C g commit -qam theirs
git -C g switch -q main
! git -C g merge -q other >/dev/null 2>&1 || {
  echo "FAIL: the merge has no conflict" >&2
  exit 1
}
grep -q '^|||||||' g/a.txt || {
  echo "FAIL: the conflict has no base section (zdiff3)" >&2
  exit 1
}
tm send-keys ' gg'
want '&filetype' NeogitStatus "neogit's status"
want "$(has 'unmerged   a.txt')" true "lists the conflict"
tm send-keys /unmerged Enter
want 'getline(".")' 'unmerged   a.txt' "the cursor on it"
tm send-keys s
want 'luaeval("#(require([[codediff.ui.lifecycle]]).get_conflict_blocks(vim.api.nvim_get_current_tabpage()) or {})")' 1 \
  "s opens codediff's conflict view with the conflict"
want 'luaeval("vim.api.nvim_buf_get_name(0):find([[:2/a.txt]], 1, true) ~= nil")' true "the cursor in ours (:2)"
result='get(getbufline(bufnr(getcwd() . "/a.txt"), 2), 0, "")'
want "$result" two "the result starts from the base"
tm send-keys 2G ' co'
want "$result" TWO "Space c o takes ours"
tm send-keys C-w j
want 'expand("%:t")' a.txt "Ctrl-w j: the result"
tm send-keys ':w' Enter
want 'join(readfile("a.txt"), ",")' one,TWO,three "it is saved without conflict markers"
tm send-keys q
want '&filetype' NeogitStatus "q goes back to neogit"
want 'trim(system("git diff --name-only --diff-filter=U"))' '' "which staged the resolved file"
want "$(has 'unmerged')" false "the status has no conflict"
want 'luaeval("vim.iter(_G.notes):filter(function(n) return n[2] >= vim.log.levels.WARN end):map(function(n) return n[1] end):join([[ / ]])")' \
  '' "no warning or error messages"
# the watcher's download fails in the read-only store (an error message, the view hangs)
want 'luaeval("vim.env.CODEDIFF_WATCHER_NO_AUTO_INSTALL")' 1 "codediff's watcher download is off"
ex 'execute("qa!")' >/dev/null 2>&1 || true
sock=${sock%.g}

# editing in a git repository: completion, diagnostics, git hunks, search and replace
mkdir repo
printf 'alpha_beta gamma\n' >repo/words.txt
printf 'local function add(a, b)\n  return a + b\nend\nprint(add(1, 2), undefined_global)\n' >repo/m.lua
{
  echo 'local function long()'
  for i in $(seq 60); do echo "  local x$i = $i"; done
  echo end
} >repo/long.lua
git -C repo init -q
git -C repo add .
git -C repo -c user.name=t -c user.email=t@t commit -qm init
tm new-session -d -s edit -c "$PWD/repo" -x 120 -y 40 "$nvim" --listen "$sock.e" -u "$init" words.txt
sock=$sock.e
want 'getline(1)' 'alpha_beta gamma' "the text file is open"
tm send-keys o alp
want 'luaeval("require([[blink.cmp]]).is_ghost_text_visible()")' true "completion shows the first item as ghost text"
tm send-keys Tab
want 'getline(2)' alpha_beta "Tab accepts the completion"
tm send-keys Escape o alp
want 'luaeval("require([[blink.cmp]]).is_menu_visible()")' true "the menu opens again"
tm send-keys Enter
want 'getline(3) . "|" . getline(4)' 'alp|' "Enter without a selected item is a new line"
# Whether blink keeps line 3's context over Enter depends on timing (a person
# typing fast or slowly sees it too): kept, it reuses the words read with line
# 3's alp as the word being typed, left out; a new context reads alp as a word,
# an exact match listed first. alpha matches alpha_beta alone either way (alph
# would still match alp: the fuzzy match allows a typo per 4 characters).
tm send-keys alpha
want 'luaeval("require([[blink.cmp]]).is_menu_visible()")' true "the menu opens"
want 'luaeval("vim.iter(require([[blink.cmp.completion.list]]).items):map(function(i) return i.label end):join([[,]])")' \
  alpha_beta "it lists alpha_beta alone"
tm send-keys C-n
want 'getline(4)' alpha_beta "Ctrl-n picks the item"
want 'luaeval("require([[blink.cmp]]).get_selected_item() ~= nil")' true "and it stays selected"
tm send-keys Enter
want 'getline(4) . "|" . line("$")' 'alpha_beta|4' "Enter takes an item picked with Ctrl-n, no new line"
tm send-keys Escape
want 'mode()' n "back in Normal mode"
tm send-keys : 'e wo'
want 'luaeval("require([[blink.cmp]]).is_menu_visible()")' true "the command line completes too"
tm send-keys Left
want 'getcmdpos() . "|" . getcmdline()' '4|e wo' "Left moves the cursor, it doesn't pick an item"
tm send-keys Escape Escape
want 'mode()' n "the command line closes"

# gitsigns: the added lines are a hunk
want 'luaeval("#(require([[gitsigns]]).get_hunks() or {})")' 1 "gitsigns sees the change"
tm send-keys gg ']h'
want 'line(".")' 2 "]h jumps to the hunk"
tm send-keys ' hs'
want 'trim(system("git diff --cached --name-only"))' words.txt "Space h s stages it"

# diagnostics: inline at the end of other lines, in the quickfix list with Space x x
ex 'luaeval("vim.diagnostic.set(vim.api.nvim_create_namespace([[test]]), 0, {{ lnum = 0, col = 0, message = [[boom happened]], severity = 1 }})")' \
  >/dev/null 2>&1 || {
  echo "FAIL: vim.diagnostic.set" >&2
  exit 1
}
# extmarks with virtual lines below (the cursor line's diagnostics)
vlines='luaeval("#vim.tbl_filter(function(m) return m[4].virt_lines ~= nil end, vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true }))")'
tm send-keys 1G
want "$vlines" 1 "the whole message below the cursor line"
tm send-keys 2G
screen 'boom happened' "a diagnostic shows inline"
want "$vlines" 0 "not below other lines"
tm send-keys ' xx'
want '&buftype' quickfix "Space x x opens the error list"
want 'getqflist()[0].text' 'boom happened' "with the diagnostic"
screen 'boom happened' "on the screen"
want "$bars" 0 "no breadcrumbs in the quickfix window"
tm send-keys ':cclose' Enter
want '&buftype' '' "back in the file"

# grug-far: search and replace in the project
tm send-keys ' sr'
want '&filetype' grug-far "Space s r opens grug-far"
# it enters Insert mode after setting its filetype: an Esc before that is lost
want 'mode()' i "in its search field"
tm send-keys Escape ':close' Enter
want '&filetype' text "it closes"

# a picker
tm send-keys ' fk'
want '&filetype' fzf "Space f k opens fzf-lua"
tm send-keys Escape
want '&filetype' text "Esc closes it"

# undo tree (built in)
tm send-keys ' u'
want '&filetype' nvim-undotree "Space u opens the undo tree"
tm send-keys ':close' Enter
want '&filetype' text "it closes"

# a snippet from friendly-snippets (Markdown: no language server here); Tab
# takes it, then jumps to its next field
tm send-keys ':e n.md' Enter
want '&filetype' markdown "a Markdown file"
tm send-keys i img
want 'luaeval("require([[blink.cmp]]).is_menu_visible()")' true "the snippet is offered"
tm send-keys Tab
want 'getline(1)' '![alt text](path) ' "Tab expands it"
want 'col(".") < 12' 1 "at its first field"
tm send-keys Tab
want 'col(".") > 12' 1 "Tab jumps to the next field"
tm send-keys Escape
want 'mode()' n "back in Normal mode"

# lua_ls: inlay hints, code actions, breadcrumbs; the cheat sheet page has none
want 'executable("lua-language-server")' 1 "lua_ls is on nvim's PATH"
tm send-keys ':e m.lua' Enter
want '&filetype' lua "the Lua file is open"
wait=60 want 'luaeval("#vim.lsp.get_clients({ bufnr = 0, name = [[lua_ls]] })")' 1 "lua_ls attaches"
want 'luaeval("vim.lsp.inlay_hint.is_enabled({ bufnr = 0 })")' true "inlay hints are on"
wait=60 want 'luaeval("#vim.diagnostic.get(0, { lnum = 3 }) > 0")' true "lua_ls reports the undefined global"
want "$bars" 1 "the file has breadcrumbs"
tm send-keys 4G '$' b
want 'expand("<cword>")' undefined_global "the cursor is on it"
want 'luaeval("#vim.api.nvim_buf_get_extmarks(0, vim.api.nvim_create_namespace([[code-action-hint]]), 0, -1, {})")' 1 \
  "a hint shows that the line has code actions"
tm send-keys ' ca'
screen 'Disable diagnostics' "Space c a lists the code actions"
tm send-keys Escape
want 'mode()' n "the list closes"
tm send-keys 4G 0fa gd
want 'line(".")' 1 "gd jumps to the definition (fzf-lua, one result)"
tm send-keys 4G 0fa viw ' sr'
want '&filetype' grug-far "Space s r on a selection opens grug-far"
want 'getline(1)' add "searching for the selection"
tm send-keys Escape ':close' Enter
want '&filetype' lua "it closes"
tm send-keys ':e long.lua' Enter
want 'expand("%")' long.lua "a long function"
# treesitter-context parses asynchronously and doesn't update when that parse
# ends: a jump while the file is still being parsed shows no header until the
# next move (even after the parse looks done, now and then), so move again
want 'luaeval("vim.treesitter.get_parser(0):is_valid(true)")' true "the file is parsed"
for _ in 1 2 3 4 5; do
  tm send-keys 49G 50G
  for _ in $(seq 20); do
    [ "$(ex "$floats" 2>/dev/null)" = 2 ] && break 2
    sleep 0.1
  done
done
want "$floats" 2 "the enclosing function stays on top" # its text and its line number
want 'line(".")' 50 "on line 50"
screen 'local function long()' "it shows the function"
tm send-keys ':e m.lua' Enter
want 'expand("%")' m.lua "back in the Lua file"
tm send-keys ' ?'
want '&filetype' cheatsheet "the cheat sheet page"
want '&winbar' '' "has no breadcrumbs"
want "$floats" 0 "and no sticky header"
ex 'execute("qa!")' >/dev/null 2>&1 || true
sock=${sock%.e}

# until FILE has the bytes of REF, for 10 seconds
same() {
  local until=$((SECONDS + 10))
  while [ "$SECONDS" -lt "$until" ]; do
    cmp -s "$1" "$2" && return 0
    sleep 0.1
  done
  echo "FAIL: $3: $1 differs from $2" >&2
  diff "$2" "$1" >&2 || true
  tm capture-pane -p >&2 || true
  exit 1
}
# a project with treefmt.toml: saving formats through treefmt, as `nix fmt`
# does; a copy formatted by treefmt itself has the expected bytes
lsp='luaeval("#vim.lsp.get_clients({ bufnr = 0, name = [[lua_ls]] })")'
# whether the buffer has a diagnostic whose source names $1
diag_from() {
  echo "luaeval(\"#vim.tbl_filter(function(d) return (d.source or [[]]):lower():find([[$1]], 1, true) ~= nil end, vim.diagnostic.get(0)) > 0\")"
}
# until Neovim has run what was scheduled before (a notification)
settled=0
settle() {
  settled=$((settled + 1))
  ex "luaeval(\"(function() vim.schedule(function() vim.g.settled = $settled end); return 0 end)()\")" >/dev/null
  want 'get(g:, "settled")' "$settled" "Neovim settles"
}
mkdir -p fmt/skip fmt/crate/src/a nofmt
# keep.lua: excluded by name, which the copy conform formats doesn't have;
# slow: a formatter that outlasts the timeout (instant on the empty probe input)
printf '%s\n' 'tree-root-file = "treefmt.toml"' 'on-unmatched = "fatal"' 'excludes = ["skip/**", "keep.lua"]' \
  '[formatter.stylua]' 'command = "stylua"' 'includes = ["*.lua"]' \
  '[formatter.nixfmt]' 'command = "nixfmt"' 'includes = ["*.nix"]' \
  '[formatter.rustfmt]' 'command = "rustfmt"' 'options = ["--edition", "2021"]' 'includes = ["*.rs"]' \
  '[formatter.slow]' 'command = "sh"' "options = [\"-c\", \"[ -s \\\"\$1\\\" ] || exit 0; sleep 7; echo slow >\\\"\$1\\\"\", \"--\"]" \
  'includes = ["*.slow"]' >fmt/treefmt.toml
for d in fmt nofmt; do
  printf 'local  t = {1,2}\nif t then print( "x" ) end\n' >$d/m.lua
  cp $d/m.lua $d/off.lua
  cp $d/m.lua $d/key.lua
done
cp fmt/m.lua fmt/keep.lua
cp fmt/m.lua fmt/skip/m.lua
printf '{a=1;b={c=2;};}\n' >fmt/f.nix
printf 'plain  text  \n' >fmt/notes.txt
printf 'a teh typo\n' >fmt/typo.txt
printf '# Title\n## Next\n' >fmt/bad.md
printf 'orig\n' >fmt/a.slow
# a crate: main.rs has `mod a;`, a.rs `mod inner;`
printf '[package]\nname = "c"\nversion = "0.1.0"\nedition = "2021"\n' >fmt/crate/Cargo.toml
printf 'mod a;\nfn main(){a::f( );}\n' >fmt/crate/src/main.rs
printf 'mod inner;\npub fn f(){inner::g( );}\n' >fmt/crate/src/a.rs
printf 'pub fn g(){let  x=1;}\n' >fmt/crate/src/a/inner.rs
cp nofmt/m.lua nofmt/s.lua
cp fmt/typo.txt fmt/bad.md nofmt/
for d in fmt nofmt; do git -C $d init -q; done
cp -r fmt fmt-orig
cp -r fmt fmt-ref
(cd fmt-ref && treefmt -q m.lua f.nix)
for f in main a; do rustfmt --edition 2021 --emit stdout <fmt/crate/src/$f.rs >fmt-ref/crate/src/$f.rs; done
tm new-session -d -s fmt -c "$PWD/fmt" -x 120 -y 40 "$nvim" --listen "$sock.f" -u "$init" m.lua
sock=$sock.f
wait=60 want "$lsp" 1 "lua_ls attaches (it formats too, treefmt wins)"
tm send-keys ':w' Enter
same fmt/m.lua fmt-ref/m.lua "saving a Lua file gives treefmt's bytes"
tm send-keys ':e f.nix' Enter
want '&filetype' nix "a Nix file"
tm send-keys ':w' Enter
same fmt/f.nix fmt-ref/f.nix "saving a Nix file gives treefmt's bytes"
# record notifications (conform reports a failed formatter with one)
ex 'luaeval("(function() local n = vim.notify; _G.notes = {}; vim.notify = function(m, ...) table.insert(_G.notes, m); return n(m, ...) end; return 0 end)()")' \
  >/dev/null || {
  echo "FAIL: recording notifications" >&2
  exit 1
}
tm send-keys ':e notes.txt' Enter ':w | let g:saved = 1' Enter
want 'get(g:, "saved")' 1 "a file no formatter matches saves"
settle
want 'luaeval("#_G.notes")' 0 "without an error (on-unmatched = fatal)"
cmp -s fmt/notes.txt fmt-ref/notes.txt || {
  echo "FAIL: the unmatched file changed" >&2
  exit 1
}
for f in keep.lua skip/m.lua; do
  tm send-keys ":e $f" Enter
  wait=60 want "$lsp" 1 "lua_ls attaches to $f"
  tm send-keys ":w | let g:saved = '$f'" Enter
  want 'get(g:, "saved")' "$f" "$f saves"
  settle
  cmp -s fmt/$f fmt-orig/$f || {
    echo "FAIL: $f, excluded by treefmt, was formatted" >&2
    exit 1
  }
done
want 'luaeval("#_G.notes")' 0 "without a notification"
# Rust: rustfmt on the buffer (no rust-analyzer here), not on a copy that
# follows `mod a;` and rewrites a.rs on disk
want 'executable("rust-analyzer")' 0 "no rust-analyzer"
tm send-keys ':e crate/src/main.rs' Enter
want '&filetype' rust "a Rust file"
tm send-keys ':w' Enter
same fmt/crate/src/main.rs fmt-ref/crate/src/main.rs "saving the crate root gives rustfmt's bytes"
tm send-keys ':e crate/src/a.rs' Enter
want 'expand("%:t")' a.rs "a module with a child module"
cmp -s fmt/crate/src/a.rs fmt-orig/crate/src/a.rs || {
  echo "FAIL: saving main.rs rewrote a.rs" >&2
  exit 1
}
tm send-keys ':w' Enter
same fmt/crate/src/a.rs fmt-ref/crate/src/a.rs "saving a nested module gives rustfmt's bytes"
cmp -s fmt/crate/src/a/inner.rs fmt-orig/crate/src/a/inner.rs || {
  echo "FAIL: saving a.rs rewrote a/inner.rs" >&2
  exit 1
}
settle
want 'luaeval("#_G.notes")' 0 "without an error"
tm send-keys ':let g:format_on_save = v:false' Enter ':e off.lua' Enter ':w | let g:saved = 2' Enter
want 'get(g:, "saved")' 2 "saved with format on save off"
cmp -s fmt/off.lua fmt-ref/off.lua || {
  echo "FAIL: vim.g.format_on_save = false still formats" >&2
  exit 1
}
tm send-keys ':e key.lua' Enter
want 'expand("%")' key.lua "another Lua file"
tm send-keys ' cf'
want 'getline(3)' '	print("x")' "Space c f formats through treefmt"
tm send-keys ':w' Enter
same fmt/key.lua fmt-ref/m.lua "with treefmt's bytes"
tm send-keys ':e typo.txt' Enter
wait=30 want "$(diag_from typos)" true "typos-lsp marks the typo"
tm send-keys ':e bad.md' Enter
wait=30 want "$(diag_from markdownlint)" true "markdownlint-cli2 reports the heading without a blank line"
# a formatter still running at exit: stopped, its copy removed
tm send-keys ':e a.slow' Enter
want 'expand("%")' a.slow "a file with a slow formatter"
tm send-keys ' cf'
want 'len(glob(".conform.*", 1, 1))' 1 "Space c f runs it on a copy"
tm send-keys ':q!' Enter
gone() {
  local until=$((SECONDS + 20))
  while tm has-session -t "$1" 2>/dev/null; do
    [ "$SECONDS" -lt "$until" ] || {
      echo "FAIL: $2" >&2
      tm capture-pane -t "$1" -p >&2
      exit 1
    }
    sleep 0.1
  done
}
gone fmt "Neovim quits with a formatter running"
sock=${sock%.f}
# a save whose formatter times out, then :wq
start=$SECONDS
tm new-session -d -s slow -c "$PWD/fmt" -x 120 -y 40 "$nvim" --listen "$sock.w" -u "$init" a.slow
sock=$sock.w
want 'expand("%")' a.slow "the slow file again"
tm send-keys ':wq' Enter
gone slow "Neovim quits after the timeout"
sock=${sock%.w}
while [ $((SECONDS - start)) -lt 9 ]; do sleep 0.2; done # past the formatter's 7 seconds
copies=$(find fmt -name '.conform.*')
[ -z "$copies" ] || {
  echo "FAIL: copies left: $copies" >&2
  exit 1
}
[ "$(cat fmt/a.slow)" = orig ] || {
  echo "FAIL: a.slow is $(cat fmt/a.slow)" >&2
  exit 1
}

# without treefmt.toml: nothing formats on save unless the project asks
tm new-session -d -s nofmt -c "$PWD/nofmt" -x 120 -y 40 "$nvim" --listen "$sock.n" -u "$init" m.lua
sock=$sock.n
wait=60 want "$lsp" 1 "lua_ls attaches"
tm send-keys ':w | let g:saved = 1' Enter
want 'get(g:, "saved")' 1 "saved"
cmp -s nofmt/m.lua nofmt/off.lua || {
  echo "FAIL: saving formats without treefmt.toml" >&2
  exit 1
}
tm send-keys ':let g:format_on_save = v:true' Enter ':w | let g:saved = 2' Enter
want 'get(g:, "saved")' 2 "saved with format on save on"
! cmp -s nofmt/m.lua nofmt/off.lua || {
  echo "FAIL: vim.g.format_on_save = true doesn't format (lua_ls)" >&2
  exit 1
}
ex 'execute("qa!")' >/dev/null 2>&1 || true
sock=${sock%.n}

# without the tools on PATH: silent, except one notice for a treefmt.toml
bare=$(tr : '\n' <<<"$PATH" | while read -r d; do
  [ -e "$d/treefmt" ] || [ -e "$d/typos-lsp" ] || [ -e "$d/markdownlint-cli2" ] || echo "$d"
done | paste -sd:)
record='lua _G.notes = {}; local n = vim.notify; vim.notify = function(m, ...) table.insert(_G.notes, m); return n(m, ...) end'
tm new-session -d -s bare -c "$PWD/nofmt" -x 120 -y 40 env PATH="$bare" "$nvim" --listen "$sock.b" --cmd "$record" -u "$init" s.lua
sock=$sock.b
want 'executable("treefmt") + executable("typos-lsp") + executable("markdownlint-cli2")' 0 "the tools are not on PATH"
wait=60 want "$lsp" 1 "lua_ls attaches"
for f in s.lua typo.txt bad.md; do
  tm send-keys ":e $f" Enter ":w | let g:saved = '$f'" Enter
  want 'get(g:, "saved")' "$f" "$f saves"
done
settle
want 'luaeval("#_G.notes")' 0 "no notification without a treefmt.toml"
cmp -s nofmt/s.lua nofmt/off.lua || {
  echo "FAIL: s.lua was formatted" >&2
  exit 1
}
tm send-keys ':e ../fmt/off.lua' Enter ':w | let g:saved = 1' Enter ':e ../fmt/f.nix' Enter ':w | let g:saved = 2' Enter
want 'get(g:, "saved")' 2 "files in the treefmt project save"
settle
want 'luaeval("#_G.notes")' 1 "one notice"
want 'luaeval("_G.notes[1]:find([[treefmt is not on PATH]], 1, true) ~= nil")' true "that treefmt is missing"
cmp -s fmt/off.lua nofmt/off.lua || {
  echo "FAIL: off.lua was formatted without treefmt" >&2
  exit 1
}
ex 'execute("qa!")' >/dev/null 2>&1 || true
sock=${sock%.b}

# Rust: rust-analyzer (rustaceanvim), code lenses, neotest, debugging, crates.nvim.
# rust-analyzer, cargo, lldb-dap on PATH and RUST_SRC_PATH set, as a dev shell
# would; crates.io is offline here.
mkdir -p crate/src deps
printf '[package]\nname = "crate"\nversion = "0.1.0"\nedition = "2021"\n' >crate/Cargo.toml
# launch.json: a plain entry is offered, one that needs VS Code's tasks is not
mkdir crate/.vscode
printf '%s\n' '{ "version": "0.2.0", "configurations": [' \
  '{ "name": "From launch.json", "type": "lldb", "request": "launch", "program": "/bin/true" },' \
  '{ "name": "Needs VS Code", "type": "lldb", "request": "launch", "program": "/bin/true", "preLaunchTask": "build" } ] }' \
  >crate/.vscode/launch.json
# main on lines 1-5, test `passes` on line 10 (its assert on 11), `fails` on 15
printf '%s\n' 'fn main() {' '    let answer = 6 * 7;' '    let doubled = answer * 2;' '    println!("answer is {doubled}");' '}' '' \
  '#[cfg(test)]' 'mod tests {' '    #[test]' '    fn passes() {' '        assert_eq!(6 * 7, 42);' '    }' '' \
  '    #[test]' '    fn fails() {' '        assert_eq!(6 * 7, 43);' '    }' '}' >crate/src/main.rs
# the project's .nvim.lua (as the rust template's), trusted: settings under
# nvim-lspconfig's name rust_analyzer
printf '%s\n' "vim.lsp.config('rust_analyzer', {" \
  "  settings = { ['rust-analyzer'] = { check = { command = 'clippy' } } }," '})' >crate/.nvim.lua
mkdir -p "$XDG_STATE_HOME/nvim"
echo "$(sha256sum <crate/.nvim.lua | cut -d' ' -f1) $PWD/crate/.nvim.lua" >>"$XDG_STATE_HOME/nvim/trust"
# a manifest with a crates.io dependency, outside the crate (cargo is offline)
printf '[package]\nname = "deps"\nversion = "0.1.0"\n\n[dependencies]\nserde = "1.0"\n' >deps/Cargo.toml
record='lua _G.notes = {}; local n = vim.notify; vim.notify = function(m, l, ...) table.insert(_G.notes, { m, l or 0 }); return n(m, l, ...) end'
# init.lua as the user's config, not -u, which skips the .nvim.lua (exrc)
mkdir -p "$XDG_CONFIG_HOME/nvim"
ln -s "$init" "$XDG_CONFIG_HOME/nvim/init.lua"
tm new-session -d -s debug -c "$PWD/crate" -x 120 -y 40 env PATH="$ra:$PATH" \
  "$nvim" --listen "$sock.3" --cmd "$record" src/main.rs
sock=$sock.3
want 'getline(3)' '    let doubled = answer * 2;' "the program is open"
wait=60 want 'luaeval("#vim.lsp.get_clients({ bufnr = 0, name = [[rust-analyzer]] })")' 1 "rustaceanvim starts rust-analyzer"
want 'luaeval("#vim.lsp.get_clients({ name = [[rust_analyzer]] })")' 0 "nvim-lspconfig's rust_analyzer doesn't start too"
want 'executable("cargo-clippy")' 0 "no clippy here (rustaceanvim would pick it by itself)"
want 'luaeval("vim.tbl_get(vim.lsp.get_clients({ name = [[rust-analyzer]] })[1].settings, [[rust-analyzer]], [[check]], [[command]]) or [[]]")' \
  clippy "the .nvim.lua settings for rust_analyzer reach it"
# rust-analyzer has loaded the crate once its code lenses are there
lens_on() {
  echo "luaeval(\"vim.iter(vim.lsp.codelens.get({ bufnr = 0 })):any(function(l) return l.lens.range.start.line == $1 end)\")"
}
wait=120 want "$(lens_on 0)" true "a code lens above main"
want "$(lens_on 9)" true "and above a test"
tm send-keys 3G F9
want 'luaeval("#require([[dap.breakpoints]]).get()[vim.api.nvim_get_current_buf()]")' 1 "F9 sets a breakpoint"
tm send-keys F5
screen 'Build and debug the tests' "F5 asks which configuration"
screen 'From launch.json' "it offers launch.json entries"
! tm capture-pane -p | grep -q 'Needs VS Code' || {
  echo "FAIL: an entry with a VS Code task is offered" >&2
  exit 1
}
tm send-keys 1 Enter
frame='luaeval("require([[dap]]).session() and require([[dap]]).session().current_frame and require([[dap]]).session().current_frame.line or 0")'
nosession='luaeval("require([[dap]]).session() == nil")'
wait=120 want "$frame" 3 "it builds and stops at the breakpoint"
screen 'answer = 42' "the panel shows the variables"
want "$bars" 1 "breadcrumbs only on the code, not on the panel"
tm send-keys F5
want "$nosession" true "F5 runs the program to its end"
screen 'answer is 84' "the REPL tab shows its output"
want '&filetype' rust "the cursor is back in the code"
tm send-keys F5
screen 'Build and debug the tests' "F5 there starts again"
tm send-keys 1 Enter
wait=120 want "$frame" 3 "and stops at the breakpoint again"
tm send-keys ' dq'
want "$nosession" true "Space d q stops it"
# the lenses above main: Run (rustaceanvim's command, in a terminal) and Debug (our lldb-dap)
tm send-keys 1G ' cl'
screen '^[0-9]\+: .*Debug' "Space c l asks which lens of the line"
tm send-keys "$(tm capture-pane -p | sed -n 's/^\([0-9]\+\): .*Run.*/\1/p' | head -1)" Enter
term_has() {
  echo "luaeval(\"vim.iter(vim.api.nvim_list_bufs()):any(function(b) return vim.bo[b].buftype == [[terminal]] and table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), [[ ]]):find([[$1]], 1, true) ~= nil end)\")"
}
wait=120 want "$(term_has 'answer is 84')" true "Run runs the program in a terminal"
tm send-keys ':wincmd p' Enter
want '&filetype' rust "back in the code"
tm send-keys 1G ' cl'
screen '^[0-9]\+: .*Debug' "the lenses again"
tm send-keys "$(tm capture-pane -p | sed -n 's/^\([0-9]\+\): .*Debug.*/\1/p' | head -1)" Enter
wait=120 want "$frame" 3 "Debug stops at the breakpoint"
tm send-keys ' dq'
want "$nosession" true "and stops"
# neotest: the test under the cursor, then a failing one, then one under the debugger
counts='luaeval("(function() local n = require([[neotest]]); local id = n.state.adapter_ids()[1]; local c = id and n.state.status_counts(id, { buffer = vim.fn.bufnr([[src/main.rs]]) }); return c and (c.passed .. [[/]] .. c.failed) or [[none]] end)()")'
tm send-keys 10G ' tr'
wait=120 want "$counts" 1/0 "Space t r runs the test: passed"
tm send-keys 15G ' tr'
wait=60 want "$counts" 1/1 "a failing test: failed"
want '&filetype' rust "the cursor stays in the code"
tm send-keys 11G F9 10G ' td'
wait=120 want "$frame" 11 "Space t d debugs the test: it stops at the breakpoint"
tm send-keys ' dq'
want "$nosession" true "and stops"
want '&filetype' rust "in the code"
tm send-keys ' ts'
want 'luaeval("#vim.tbl_filter(function(w) return vim.bo[vim.api.nvim_win_get_buf(w)].filetype == [[neotest-summary]] end, vim.api.nvim_list_wins())")' \
  1 "Space t s opens the summary"
tm send-keys ' ts'
want 'luaeval("#vim.tbl_filter(function(w) return vim.bo[vim.api.nvim_win_get_buf(w)].filetype == [[neotest-summary]] end, vim.api.nvim_list_wins())")' \
  0 "and closes it"
want '&filetype' rust "in the code"
want 'luaeval("#require([[dap]]).configurations.rust")' 2 "F5 still has its two entries, nothing added"
# Rust keys
tm send-keys ' rc'
want 'expand("%:t")' Cargo.toml "Space r c opens Cargo.toml"
# crates.nvim offline: its language server attaches, the versions can't load, no messages
tm send-keys ':e ../deps/Cargo.toml' Enter
want 'expand("%:p:h:t")' deps "a manifest with a dependency"
want 'luaeval("#vim.lsp.get_clients({ bufnr = 0, name = [[crates.nvim]], method = [[textDocument/completion]] })")' 1 \
  "crates.nvim completes in Cargo.toml (an in-process language server)"
marks='(function() local ms = vim.api.nvim_buf_get_extmarks(0, vim.api.nvim_create_namespace([[crates.nvim]]), 0, -1, { details = true }); local n = 0; for _, m in ipairs(ms) do local t = vim.iter(m[4].virt_text or {}):map(function(c) return c[1] end):join(); n = n + (t:find([[Loading]]) and not t:find([[rror]]) and 1 or 0) end; return n .. [[/]] .. #ms end)()'
# a failed fetch never ends the "Loading" (crates.nvim waits for both requests)
want "luaeval(\"$marks\")" 1/1 "offline the dependency shows Loading, no error"
want 'luaeval("vim.iter(vim.api.nvim_get_proc_children(vim.fn.getpid())):any(function(p) local f = io.open([[/proc/]] .. p .. [[/comm]]); local c = f and f:read([[l]]); if f then f:close() end; return c == [[curl]] end)")' \
  false "its fetches have failed"
settle
want 'luaeval("#vim.tbl_filter(function(n) return n[2] >= vim.log.levels.WARN end, _G.notes)")' 0 "no warning or error messages"
want "luaeval(\"$marks\")" 1/1 "and no error in Cargo.toml later"
want 'luaeval("#vim.diagnostic.get(0)")' 0 "nor diagnostics"
ex 'execute("qa!")' >/dev/null 2>&1 || true
sock=${sock%.3}

# Tasks: Space m b builds into the quickfix list, Space m c runs the check in a
# terminal, Space m t / Ctrl-/ toggles a terminal. A cargo workspace (its
# members' paths in cargo's output are relative to the workspace), Neovim in a
# member's src, without rust-analyzer.
mkdir -p ws/app/src
printf '[workspace]\nmembers = ["app"]\nresolver = "2"\n' >ws/Cargo.toml
printf '[package]\nname = "app"\nversion = "0.1.0"\nedition = "2021"\n' >ws/app/Cargo.toml
printf '%s\n' 'fn main() {' '    let answer = 6 * 7;' '    println!("{}", answer * nope);' '}' >ws/app/src/main.rs
git -C ws init -q
tm new-session -d -s tasks -c "$PWD/ws/app/src" -x 120 -y 40 "$nvim" --listen "$sock.k" --cmd "$record" -u "$init" main.rs
sock=$sock.k
want 'getline(3)' '    println!("{}", answer * nope);' "a program with a compile error"
# the first two words of the last notification
note='luaeval("(((_G.notes[#_G.notes] or {})[1] or [[]]):match([[^%a+ ?%a*]]) or [[]])")'
# the quickfix list's entries with a file, as file:line
qf='luaeval("vim.iter(vim.fn.getqflist()):filter(function(e) return e.valid == 1 and e.bufnr > 0 end):map(function(e) return vim.api.nvim_buf_get_name(e.bufnr) .. [[:]] .. e.lnum end):join([[ ]])")'
qfwin='luaeval("vim.fn.getqflist({ winid = 0 }).winid ~= 0")'
tm send-keys ' mb'
wait=120 want "$note" 'Build failed' "Space m b builds: it fails"
want "$qf" "$PWD/ws/app/src/main.rs:3" "the quickfix list has the error at its file and line"
want "$qfwin" true "the quickfix list opens"
want '&filetype' rust "the cursor stays in the code"
sed -i 's/answer \* nope/answer * 2/' ws/app/src/main.rs
tm send-keys ' mb'
wait=120 want "$note" 'Build succeeded' "fixed, the build succeeds"
want "$qf" '' "the quickfix list has no error"
want "$qfwin" false "and is closed"
# the nearest marker picks the command; in one directory a Makefile wins over
# flake.nix (every project has a flake, for its dev shell)
mkdir -p fl/sub
printf 'all:\n\ttouch built\n' >fl/Makefile
cp fl/Makefile fl/sub/
echo '{ outputs = _: { }; }' >fl/flake.nix
echo x >fl/x.txt
echo x >fl/sub/x.txt
tm send-keys ":e $PWD/fl/sub/x.txt" Enter ' mb'
want "filereadable('$PWD/fl/sub/built')" 1 "a Makefile below a flake.nix: make, in its directory"
want "$note" 'Build succeeded' "it succeeds"
tm send-keys ":e $PWD/fl/x.txt" Enter ' mb'
want "filereadable('$PWD/fl/built')" 1 "a Makefile next to a flake.nix: make"
want "$note" 'Build succeeded' "it succeeds"
tm send-keys ":e $PWD/ws/app/src/main.rs" Enter
want '&filetype' rust "back in the code"
# the project's command (vim.b over vim.g) and errorformat
tm send-keys ":let g:build_cmd = 'exit 0' | let b:build_cmd = 'echo app/Cargo.toml:3:1: boom; exit 1' | let b:build_efm = '%f:%l:%c: %m'" Enter
tm send-keys ' mb'
want "$note" 'Build failed' "vim.b.build_cmd wins"
want "$qf" "$PWD/ws/app/Cargo.toml:3" "parsed with vim.b.build_efm, relative to the root"
tm send-keys ':unlet b:build_cmd' Enter ' mb'
want "$note" 'Build succeeded' "then vim.g.build_cmd"
# dotnet (an SDK isn't needed): an error at a position is an entry; output
# without one (restore, MSBuild, no dotnet) goes into the list as it is
mkdir dn
touch dn/App.csproj
echo 'class P {}' >dn/Program.cs
printf '%s\n' "$PWD/dn/App.csproj : error NU1101: Unable to find package Nope. [$PWD/dn/App.csproj]" \
  'MSBUILD : error MSB1011: more than one project file' 'sh: dotnet: not found' >dn/raw.txt
printf '%s\n' "$PWD/dn/Program.cs(3,5): error CS1002: ; expected [$PWD/dn/App.csproj]" >dn/pos.txt
qftext='luaeval("vim.iter(vim.fn.getqflist()):map(function(e) return e.text end):join([[|]])")'
tm send-keys ":e $PWD/dn/Program.cs" Enter ":let b:build_cmd = 'cat raw.txt; exit 1'" Enter ' mb'
want "$note" 'Build failed' "a failed dotnet build"
want "$qftext" "$(paste -sd'|' dn/raw.txt)" "without positions: its output in the quickfix list"
want "$qfwin" true "which opens"
tm send-keys ":let b:build_cmd = 'cat pos.txt; exit 1'" Enter ' mb'
want "$qf" "$PWD/dn/Program.cs:3" "an error at a position: an entry (dotnet's errorformat)"
tm send-keys ":e $PWD/ws/app/src/main.rs" Enter
want '&filetype' rust "back in the code"
# until process $1 is gone (a zombie counts)
dead() {
  local until=$((SECONDS + 10))
  while [ -e "/proc/$1" ] && ! grep -q ') Z ' "/proc/$1/stat" 2>/dev/null; do
    [ "$SECONDS" -lt "$until" ] || {
      echo "FAIL: $2: process $1 still runs" >&2
      exit 1
    }
    sleep 0.1
  done
}
# every build's end, also a stopped one's (User BuildFinished)
ex 'luaeval("vim.api.nvim_create_autocmd([[User]], { pattern = [[BuildFinished]], callback = function() vim.g.finished = (vim.g.finished or 0) + 1 end }) and 0")' >/dev/null
builds_failed='luaeval("#vim.tbl_filter(function(n) return n[1]:find([[Build failed]], 1, true) ~= nil end, _G.notes)")'
ex "execute('let g:failed = $builds_failed')" >/dev/null
pids="filereadable('$PWD/ws/sleep.pid') ? len(readfile('$PWD/ws/sleep.pid')) : 0"
tm send-keys ":let g:build_cmd = 'sleep 30 & echo \$! >>sleep.pid; wait'" Enter ' mb'
want "$pids" 1 "a long build runs"
want "$note" 'Building' "and says so"
tm send-keys ' mb'
want "$pids" 2 "building again starts a new one"
dead "$(sed -n 1p ws/sleep.pid)" "building again stops the running build"
tm send-keys ' ms'
dead "$(sed -n 2p ws/sleep.pid)" "Space m s stops the build"
want "$note" 'Build stopped' "and says so"
want 'get(g:, "finished")' 2 "both builds have ended"
want "$builds_failed - g:failed" 0 "a stopped build reports no failure"
# the check: in a terminal split, the cursor stays in the code
tm send-keys ":let g:check_cmd = 'echo check \$((6*7))'" Enter ' mc'
want "$(term_has 'check 42')" true "Space m c runs vim.g.check_cmd in a terminal"
want "$note" 'Check passed' "and reports the result"
want '&filetype' rust "the cursor stays in the code"
tm send-keys ":let g:check_cmd = 'seq 100; echo again \$((6*7))'" Enter ' mc'
want "$(term_has 'again 42')" true "Space m c again"
screen 'again 42' "the split shows the end of the output"
terms='luaeval("#vim.tbl_filter(function(w) return vim.bo[vim.api.nvim_win_get_buf(w)].buftype == [[terminal]] end, vim.api.nvim_list_wins())")'
want "$terms" 1 "in the same split"
failed='luaeval("#vim.tbl_filter(function(n) return n[1]:find([[Check failed]], 1, true) ~= nil end, _G.notes)")'
tm send-keys ":let g:check_cmd = 'sleep 30'" Enter ' mc' ' ms'
want "$note" 'Check stopped' "Space m s stops the check"
want "$failed" 0 "no failure"
# the terminal: toggles, keeps its shell, starts in the project (the git root)
tm send-keys ' mt'
want '&buftype' terminal "Space m t opens the terminal"
want 'mode()' t "in Terminal mode"
want 'luaeval("vim.uv.fs_readlink([[/proc/]] .. vim.fn.jobpid(vim.bo.channel) .. [[/cwd]])")' "$PWD/ws" \
  "its shell runs in the project"
ex 'execute("let g:tb = bufnr()")' >/dev/null
tm send-keys "echo \$((6*7))x" Enter
want "$(term_has 42x)" true "it runs a command"
tm send-keys C-_
want "&buftype" '' "Ctrl-/ in Terminal mode closes it"
want 'len(win_findbuf(g:tb))' 0 "its window is gone"
tm send-keys ' mt'
want 'bufnr() == g:tb' 1 "Space m t opens the same terminal"
want "$(term_has 42x)" true "with its output"
want 'mode()' t "in Terminal mode"
want 'maparg("<Esc>", "t") . maparg("<Esc><Esc>", "t") . maparg("<M-Esc>", "t")' '' "Esc stays the program's"
tm send-keys C-\\ C-n
want 'mode() . &buftype' nterminal "Ctrl-\\ Ctrl-n: Normal mode in the terminal"
tm send-keys C-_
want 'len(win_findbuf(g:tb))' 0 "Ctrl-/ in Normal mode closes it"
# the terminal as the only window: the code takes its place
tm send-keys ' mt'
want 'bufnr() == g:tb' 1 "open again"
tm send-keys C-\\ C-n ':only' Enter
want 'winnr("$") . &buftype' 1terminal "the terminal alone in the tab"
tm send-keys ' mt'
want '&filetype' rust "Space m t shows the code in its place"
want 'jobwait([getbufvar(g:tb, "&channel")], 0)[0]' -1 "the shell still runs"
tm send-keys ' mt'
want 'bufnr() == g:tb' 1 "Space m t opens it again"
tm send-keys C-_
want 'len(win_findbuf(g:tb))' 0 "Ctrl-/ closes it"
# quitting stops a running build
tm send-keys ' mb'
want "$pids" 3 "a long build runs"
ex 'execute("qa!")' >/dev/null 2>&1 || true
dead "$(sed -n 3p ws/sleep.pid)" "quitting Neovim stops the build"

# C#: easy-dotnet.nvim with its server EasyDotnet from Nix (pkgs/easydotnet).
# No .NET SDK here: a dotnet that logs its arguments and fails, as a dotnet
# too old for the tool would. Nothing installs the tool (dotnet tool install),
# roslyn_ls stays the one C# language server.
mkdir -p cs/T stub
printf '%s\n' '<Solution>' '  <Project Path="T/T.csproj" />' '</Solution>' >cs/app.slnx
printf '%s\n' '<Project Sdk="Microsoft.NET.Sdk">' '</Project>' >cs/T/T.csproj
printf '%s\n' 'namespace T;' '' 'public class UnitTest' '{' '}' >cs/T/UnitTest.cs
printf '#!%s\necho "$*" >>%s\nexit 1\n' "$(command -v bash)" "$PWD/dotnet.log" >stub/dotnet
printf '#!%s\nexec sleep 300\n' "$(command -v bash)" >stub/roslyn-language-server
chmod +x stub/*
marker="$XDG_DATA_HOME/nvim/easy-dotnet/easy_dotnet_installed"
# the language servers enabled for C# files
cs_servers='luaeval("vim.iter(vim.tbl_keys(vim.lsp._enabled_configs)):filter(function(n) return vim.tbl_contains(vim.lsp.config[n] and vim.lsp.config[n].filetypes or {}, [[cs]]) end):join([[,]])")'
loud='luaeval("vim.iter(_G.notes):filter(function(n) return n[2] >= vim.log.levels.WARN end):map(function(n) return n[1] end):join([[ / ]])")'
tm new-session -d -s cs -c "$PWD/cs" -x 120 -y 40 env PATH="$PWD/stub:$PATH" "$nvim" --listen "$sock.c" --cmd "$record" -u "$init" T/UnitTest.cs
sock=$sock.c
want '&filetype' cs "a C# file"
want 'exists(":Dotnet")' 2 "easy-dotnet's :Dotnet"
want 'executable("dotnet-easydotnet")' 1 "its server, EasyDotnet, is on nvim's PATH"
want "$cs_servers" roslyn_ls "roslyn_ls is the one C# language server, not easy-dotnet's"
want 'luaeval("vim.iter(require([[neotest.config]]).adapters):map(function(a) return a.name end):join([[,]])")' \
  rustaceanvim,easy-dotnet "neotest runs C# tests through easy-dotnet"
want 'maparg("<Space>nt", "n", 0, 1)->get("desc", "")' 'Test runner' "Space n t in a C# file"
want 'luaeval("vim.iter(require([[dap]]).configurations.cs):map(function(c) return c.name end):join([[,]])")' \
  'Build and debug' "F5 starts its build and debug, no entry of easy-dotnet's to pick"
want 'luaeval("require([[dap]]).adapters[ [[easy-dotnet]] ] ~= nil")' true "the runner's debug adapter is there"
want 'luaeval("#vim.api.nvim_get_autocmds({ event = [[BufReadPost]], pattern = [[*.cs]] })")' 0 \
  "no namespace and class written into a new, empty .cs file"
tm send-keys ':Dotnet _server update' Enter
settle
sleep 2 # the install would follow the failed version check
! grep -q tool dotnet.log 2>/dev/null || {
  echo "FAIL: easy-dotnet ran dotnet $(grep tool dotnet.log)" >&2
  exit 1
}
[ ! -e "$marker" ] || {
  echo "FAIL: easy-dotnet wrote its install marker" >&2
  exit 1
}
want 'luaeval("_G.notes[#_G.notes][1]:find([[from Nix]], 1, true) ~= nil")' true ":Dotnet _server update says where the server comes from"
ex 'execute("qa!")' >/dev/null 2>&1 || true
sock=${sock%.c}
# without any dotnet: silent; the server starts offline on its own runtime
# (and then reports that it finds no SDK to load the solution with)
tm new-session -d -s cs2 -c "$PWD/cs" -x 120 -y 40 "$nvim" --listen "$sock.d" --cmd "$record" -u "$init" T/UnitTest.cs
sock=$sock.d
want 'executable("dotnet")' 0 "no dotnet"
want '&filetype' cs "a C# file"
settle
want "$loud" '' "no warning or error messages"
want 'execute("messages")->stridx("Coroutine failed")' -1 "no error from easy-dotnet"
tm send-keys ':Dotnet _server start' Enter
wait=60 want 'luaeval("require([[easy-dotnet.rpc.server]]).ready")' true "its server starts"
ex 'execute("qa!")' >/dev/null 2>&1 || true
sock=${sock%.d}
echo ok
