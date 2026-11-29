# The cheat sheets and debugging (flake check `neovim`): Neovim with the
# home-manager config in tmux, driven by keys, its state read over --listen.
# Args: NVIM INIT_LUA. HOME and XDG_* point at a scratch home with the plugins.
set -euo pipefail
nvim=$1 init=$2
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

# debugging (Rust: cargo and lldb-dap are on PATH, as a dev shell would put them)
mkdir -p crate/src
printf '[package]\nname = "crate"\nversion = "0.1.0"\nedition = "2021"\n' >crate/Cargo.toml
# launch.json: a plain entry is offered, one that needs VS Code's tasks is not
mkdir crate/.vscode
printf '%s\n' '{ "version": "0.2.0", "configurations": [' \
  '{ "name": "From launch.json", "type": "lldb", "request": "launch", "program": "/bin/true" },' \
  '{ "name": "Needs VS Code", "type": "lldb", "request": "launch", "program": "/bin/true", "preLaunchTask": "build" } ] }' \
  >crate/.vscode/launch.json
printf 'fn main() {\n    let answer = 6 * 7;\n    let doubled = answer * 2;\n    println!("answer is {doubled}");\n}\n' >crate/src/main.rs
tm new-session -d -s debug -c "$PWD/crate" -x 120 -y 40 "$nvim" --listen "$sock.3" -u "$init" src/main.rs
sock=$sock.3
want 'getline(3)' '    let doubled = answer * 2;' "the program is open"
tm send-keys 3G F9
want 'luaeval("#require([[dap.breakpoints]]).get()[vim.api.nvim_get_current_buf()]")' 1 "F9 sets a breakpoint"
tm send-keys F5
screen 'Build and debug the tests' "F5 asks which configuration"
screen 'From launch.json' "it offers launch.json entries"
! tm capture-pane -p | grep -q 'Needs VS Code' || { echo "FAIL: an entry with a VS Code task is offered" >&2; exit 1; }
tm send-keys 1 Enter
frame='luaeval("require([[dap]]).session() and require([[dap]]).session().current_frame and require([[dap]]).session().current_frame.line or 0")'
wait=120 want "$frame" 3 "it builds and stops at the breakpoint"
screen 'answer = 42' "the panel shows the variables"
tm send-keys F5
want 'luaeval("require([[dap]]).session() == nil")' true "F5 runs the program to its end"
screen 'answer is 84' "the REPL tab shows its output"
want '&filetype' rust "the cursor is back in the code"
tm send-keys F5
screen 'Build and debug the tests' "F5 there starts again"
tm send-keys 1 Enter
wait=120 want "$frame" 3 "and stops at the breakpoint again"
ex 'execute("qa!")' >/dev/null 2>&1 || true
echo ok
