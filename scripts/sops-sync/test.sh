# shellcheck shell=bash
# Tests for sops-sync's guard on new access, run while building it
# (scripts/default.nix). Runs the script's source (its runtime sops would
# shadow the stub) under the strict options writeShellApplication adds, with
# stubs for nix (host roles from $ROLES) and sops (records updatekeys), local
# git repositories and no terminal.
# usage: test.sh <path to sops-sync.sh>
set -euo pipefail
src="$1"
work=$(mktemp -d)
export HOME="$work/home" GIT_CONFIG_GLOBAL="$work/gitconfig" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$work/bin"
git config --global user.name test
git config --global user.email test@example.invalid
git config --global init.defaultBranch main
cat >"$work/bin/nix" <<STUB
#!$BASH
printf '%s' "\$ROLES"
STUB
cat >"$work/bin/sops" <<STUB
#!$BASH
echo "sops \$*" >>"\$CALLS"
STUB
chmod +x "$work/bin/"*
export PATH="$work/bin:$PATH" CALLS="$work/calls"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}
key() { printf 'age1%058d\n' "$1"; } # a well-formed age public key per number
fpr=0123456789ABCDEF0123456789ABCDEF01234567
roles='{"desk":"workstation","srv":"server"}'

repo="$work/config" secrets="$work/secrets"
git init --quiet "$repo"
mkdir -p "$repo/keys/hosts"
touch "$repo/flake.nix"
echo "pgp $fpr" >"$repo/keys/admins"
key 1 >"$repo/keys/hosts/desk.age"
key 2 >"$repo/keys/hosts/srv.age"
git init --quiet "$secrets"
mkdir -p "$secrets/hosts/_shared" "$secrets/hosts/srv"
touch "$secrets/hosts/_shared/user-secrets.yaml" "$secrets/hosts/srv/secrets.yaml"

# run <args...>: rc, output and sops calls of one run, no terminal
run() {
  : >"$CALLS"
  rc=0
  (cd "$repo" && ROLES=${ROLES:-$roles} bash -o errexit -o nounset -o pipefail "$src" \
    --secrets "$secrets" "$@" </dev/null) >"$work/out" 2>&1 || rc=$?
}
said() { grep -qF -- "$1" "$work/out"; }
reencrypted() { grep -q "updatekeys" "$CALLS"; }
refused() { # <label> <key named in the listing>
  ((rc != 0)) || fail "$1: exited 0"
  said "$2" || fail "$1: $2 not listed: $(cat "$work/out")"
  ! reencrypted || fail "$1: re-encrypted anyway"
  git -C "$repo" checkout --quiet -- keys
}

# The committed state: written without re-encrypting, then committed
run --no-reencrypt
((rc == 0)) || fail "--no-reencrypt exited $rc: $(cat "$work/out")"
git -C "$secrets" add -A
git -C "$secrets" commit --quiet -m base
git -C "$repo" add -A
git -C "$repo" commit --quiet -m base

# Nothing new: re-encrypts without asking
run
((rc == 0)) || fail "unchanged: exited $rc: $(cat "$work/out")"
reencrypted || fail "unchanged: nothing re-encrypted"

# A new admin key (what an agent could add): listed, refused without a terminal
echo "age $(key 9)" >>"$repo/keys/admins"
run
refused "new admin" "$(key 9)"

# A known server key moved to the workstation secrets by a role change
ROLES='{"desk":"workstation","srv":"workstation"}' run
refused "role change" "$(key 2)"

# A replaced host key: refused, unless it is the --allow-host one
key 8 >"$repo/keys/hosts/desk.age"
run --allow-host srv
refused "replaced key, other host allowed" "$(key 8)"
key 8 >"$repo/keys/hosts/desk.age"
run --allow-host desk
((rc == 0)) || fail "replaced key of --allow-host: exited $rc: $(cat "$work/out")"
reencrypted || fail "replaced key of --allow-host: nothing re-encrypted"

echo "sops-sync tests passed"
