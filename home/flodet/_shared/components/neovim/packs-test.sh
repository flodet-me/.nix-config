# A project's plugins (flake check `neovim-packs`, docs/neovim.md "Plugins from
# the project"): a fake dev shell exports NVIM_PROJECT_PACKS with a dummy
# pack; headless Neovim with the home-manager config loads it only with the
# variable and only when the directory is trusted, before the trusted
# .nvim.lua, which requires it; an untrusted .nvim.lua doesn't run; a pack
# that arrives with direnv after startup (User DirenvLoaded) loads too.
# Args: NVIM INIT_LUA. XDG_DATA_HOME has the plugins; config and state are
# made here.
set -euo pipefail
nvim=$1 init=$2
export XDG_CONFIG_HOME=$PWD/packs-config XDG_STATE_HOME=$PWD/packs-state
mkdir -p "$XDG_CONFIG_HOME/nvim" "$XDG_STATE_HOME/nvim"
# the user's config, not -u, which skips the .nvim.lua (exrc)
ln -s "$init" "$XDG_CONFIG_HOME/nvim/init.lua"

# the dev shell's pack: a start plugin (plugin/ counts its loads, lua/ a module
# to require) and an opt one the .nvim.lua adds
packs=$PWD/packs
mkdir -p "$packs/pack/project/start/dummy/plugin" "$packs/pack/project/start/dummy/lua" \
  "$packs/pack/project/opt/extra/plugin"
echo 'vim.g.dummy_plugin = (vim.g.dummy_plugin or 0) + 1' >"$packs/pack/project/start/dummy/plugin/dummy.lua"
echo "return { hello = function() return 'hi' end }" >"$packs/pack/project/start/dummy/lua/dummy.lua"
echo 'vim.g.dummy_extra = 1' >"$packs/pack/project/opt/extra/plugin/extra.lua"

# the project's trusted .nvim.lua sets the plugin up
mkdir project
printf '%s\n' "local ok, dummy = pcall(require, 'dummy')" \
  "vim.g.dummy_setup = ok and dummy.hello() or 'missing'" \
  "if ok then vim.cmd.packadd('extra') end" >project/.nvim.lua
trust() { echo "$1" >>"$XDG_STATE_HOME/nvim/trust"; }
trust "$(sha256sum <project/.nvim.lua | cut -d' ' -f1) $PWD/project/.nvim.lua"
# the same file in a project that was never trusted
mkdir untrusted
cp project/.nvim.lua untrusted/

# headless Neovim in DIR with the environment after it (env's arguments),
# prints g:dummy_setup, g:dummy_plugin (how often it loaded), g:dummy_extra
# (0: unset) and whether init.lua ran to its end (its last mapping); stdin is
# closed, so a trust prompt is answered with its default (ignore)
err=$PWD/nvim-stderr
state='[get(g:, "dummy_setup", 0), get(g:, "dummy_plugin", 0), get(g:, "dummy_extra", 0), maparg("<C-_>", "n") != ""]'
run() {
  local dir=$1
  shift
  (cd "$dir" && timeout 30 env "$@" "$nvim" --headless "${extra[@]}" \
    +"lua io.stdout:write(vim.fn.string(vim.fn.eval('$state')))" +qa! </dev/null 2>"$err")
}
check() {
  local got
  got=$(run "${@:3}") || {
    echo "FAIL: $2: Neovim failed or hung (got $got)" >&2
    cat "$err" >&2
    exit 1
  }
  [ "$got" = "$1" ] || {
    echo "FAIL: $2: got $got, want $1" >&2
    cat "$err" >&2
    exit 1
  }
  echo "ok: $2"
}
extra=()
check "['missing', 0, 0, 1]" "without the variable no pack (the .nvim.lua runs)" \
  project NVIM_PROJECT_PACKS=
check "['missing', 0, 0, 1]" "an untrusted pack directory is not loaded" \
  project NVIM_PROJECT_PACKS="$packs"
trust "directory $packs"
check "['hi', 1, 1, 1]" "a trusted pack: the .nvim.lua requires it and adds its opt plugin, its start plugin loads" \
  project NVIM_PROJECT_PACKS="$packs"
check "['hi', 1, 1, 1]" "a missing directory in the list is skipped" \
  project NVIM_PROJECT_PACKS="$PWD/none:$packs"
ln -s "$packs" packs-link
check "['hi', 1, 1, 1]" "a link to a trusted pack loads it" \
  project NVIM_PROJECT_PACKS="$PWD/packs-link"
# Neovim's exrc prompt answered with ignore: the pack loads, the file doesn't run
check "[0, 1, 0, 1]" "an untrusted .nvim.lua doesn't run" \
  untrusted NVIM_PROJECT_PACKS="$packs"
# direnv.vim loads the dev shell after startup: it sets the variable and
# fires User DirenvLoaded (once more on every BufEnter in the project)
extra=(+"let \$NVIM_PROJECT_PACKS = '$packs'" +'doautocmd User DirenvLoaded' +'doautocmd User DirenvLoaded'
  +"lua vim.g.dummy_setup = require('dummy').hello()")
check "['hi', 1, 0, 1]" "a pack direnv loads after startup: start plugin loaded, its modules found" \
  project NVIM_PROJECT_PACKS=
echo ok
