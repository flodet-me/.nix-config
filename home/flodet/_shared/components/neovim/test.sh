# The cheat sheet (flake check `neovim`): Neovim with the home-manager config
# in tmux, driven by keys, its state read over --listen.
# Args: NVIM INIT_LUA. HOME and XDG_* point at a scratch home with the plugins.
set -euo pipefail
nvim=$1 init=$2
sock=$PWD/nvim.sock tsock=$PWD/tmux.sock
tm() { tmux -S "$tsock" -f /dev/null "$@"; }
ex() { timeout 2 "$nvim" --server "$sock" --remote-expr "$1"; }
# windows showing the cheat sheet (which-key's popup is a float too)
floats='luaeval("#vim.tbl_filter(function(w) return vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, 1, false)[1]:find([[keys you need]]) ~= nil end, vim.api.nvim_list_wins())")'
# until [ "$(ex EXPR)" = WANT ], 100 tries
want() {
  for _ in $(seq 100); do
    [ "$(ex "$1" 2>/dev/null)" = "$2" ] && return 0
    sleep 0.1
  done
  echo "FAIL: $3: $1 is $(ex "$1" 2>&1), not $2" >&2
  tm capture-pane -p >&2 || true
  exit 1
}

tm new-session -d -x 120 -y 40 "$nvim" --listen "$sock" -u "$init"
want "$floats" 1 "a start without files shows the cheat sheet"
tm capture-pane -p | grep -q 'Neovim: the keys you need' || { echo "FAIL: its text" >&2; exit 1; }
tm send-keys i
want "$floats" 0 "a typed key closes it"
want 'mode()' n "that key does nothing else"
tm send-keys ' ?'
want "$floats" 1 "Space ? shows it"
tm send-keys x
want "$floats" 0 "x closes it"
tm send-keys i hello Escape
want 'getline(1)' hello "later keys work (x deleted nothing)"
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
want "$floats" 0 "no cheat sheet with a file"
ex 'execute("qa!")' >/dev/null 2>&1 || true
echo ok
