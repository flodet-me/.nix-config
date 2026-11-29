# The cheat sheet (flake check `neovim`): Neovim with the home-manager config
# in tmux, driven by keys, its state read over --listen.
# Args: NVIM INIT_LUA. HOME and XDG_* point at a scratch home with the plugins.
set -euo pipefail
nvim=$1 init=$2
sock=$PWD/nvim.sock tsock=$PWD/tmux.sock
tm() { tmux -S "$tsock" -f /dev/null "$@"; }
ex() { timeout 2 "$nvim" --server "$sock" --remote-expr "$1"; }
# the start sheet (start.txt): virtual lines in the empty buffer
marks='luaeval("#vim.api.nvim_buf_get_extmarks(0, vim.api.nvim_create_namespace([[cheatsheet]]), 0, -1, {})")'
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
screen() { tm capture-pane -p | grep -q "$1" || { echo "FAIL: $2" >&2; tm capture-pane -p >&2; exit 1; }; }

tm new-session -d -x 120 -y 40 "$nvim" --listen "$sock" -u "$init"
want "$marks" 1 "a start without files shows the cheat sheet"
screen 'Welcome to Neovim' "it is on the screen"
! tm capture-pane -p | grep -q 'NVIM v' || { echo "FAIL: Neovim's intro is still shown" >&2; exit 1; }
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
echo ok
