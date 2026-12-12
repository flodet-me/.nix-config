# shellcheck shell=bash
# Tests for nix-config-register, run while building it (scripts/default.nix).
# usage: register-test.sh <path to nix-config-register>; local repos and
# stubs for nix, gpg, sops-sync and systemctl only.
set -euo pipefail
register="$1"
work=$(mktemp -d)
export HOME="$work/home" GIT_CONFIG_GLOBAL="$work/gitconfig" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$work/bin"
git config --global user.name test
git config --global user.email test@example.invalid
git config --global init.defaultBranch main
# nix-config-register runs with signing on, as on the workstations; the stub
# gpg below cannot sign, so a commit of it that asks for a signature (one
# more PIN prompt) fails
printf '[include]\n\tpath = %s\n[commit]\n\tgpgsign = true\n' "$GIT_CONFIG_GLOBAL" >"$work/gitconfig-signing"
host=$(uname -n)

# nix: `flake update secrets` locks the secrets' HEAD; gpg: a YubiKey when
# $YUBIKEY is set; sops-sync: re-encrypts for this host, then fails on $SOPS_FAIL
cat >"$work/bin/nix" <<'STUB'
#!/usr/bin/env bash
echo "nix $*" >>"$CALLS"
[[ "$*" == "flake update secrets" ]] && git -C "$SECRETS" rev-parse HEAD >flake.lock
STUB
cat >"$work/bin/gpg" <<'STUB'
#!/usr/bin/env bash
[[ -n ${YUBIKEY:-} ]]
STUB
# systemctl: records; starting the checkout unit fails on $CHECKOUT_FAIL
cat >"$work/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
echo "systemctl $*" >>"$CALLS"
[[ -z ${CHECKOUT_FAIL:-} || "$*" != *nix-config-checkout* ]]
STUB
cat >"$work/bin/sops-sync" <<'STUB'
#!/usr/bin/env bash
echo "sops-sync $*" >>"$CALLS"
[[ $1 == --secrets ]] && echo "encrypted for $(uname -n)" >"$2/secrets.yaml"
[[ -z ${SOPS_FAIL:-} ]] || exit 1 # after writing, as a cancelled PIN can
[[ -z ${SOPS_HUP:-} ]] || { kill -HUP "$PPID"; exit 129; } # the window was closed
STUB
# the build sandbox has no /usr/bin/env
sed -i "1s|.*|#!$(command -v bash)|" "$work/bin/"*
chmod +x "$work/bin/"*
export PATH="$work/bin:$PATH" CALLS="$work/calls"
export XDG_STATE_HOME="$work/state" XDG_RUNTIME_DIR="$work/run"
pending="$XDG_STATE_HOME/nix-config/setup-pending"
mkdir -p "$XDG_RUNTIME_DIR"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

# GitHub's secrets: history the install has never seen
git init --quiet "$work/origin"
echo published >"$work/origin/secrets.yaml"
git -C "$work/origin" add -A
git -C "$work/origin" commit --quiet -m published
git -C "$work/origin" config receive.denyCurrentBranch updateInstead # pushed to in tests
url="file://$work/origin"

# What install-host and nix-config-checkout leave: a secrets repo with one
# unrelated commit, a fresh checkout with the host key uncommitted
setup() {
  rm -rf "$work/secrets" "$work/config" "$CALLS"
  export SECRETS="$work/secrets"
  git init --quiet "$SECRETS"
  echo "from the stick, registered" >"$SECRETS/secrets.yaml"
  git -C "$SECRETS" add -A
  git -C "$SECRETS" commit --quiet -m "install"
  install_rev=$(git -C "$SECRETS" rev-parse HEAD)
  git init --quiet "$work/config"
  mkdir -p "$work/config/keys/hosts"
  echo published-lock >"$work/config/flake.lock"
  echo "{ }" >"$work/config/flake.nix"
  git -C "$work/config" add -A
  git -C "$work/config" commit --quiet -m main
  rm -rf "$work/config-origin"
  git clone --quiet --bare "$work/config" "$work/config-origin"
  git -C "$work/config" remote add origin "file://$work/config-origin"
  echo key >"$work/config/keys/hosts/$host.age"
  echo wip >"$work/config/wip.txt" # the user's own work: never committed
  mkdir -p "$(dirname "$pending")"
  touch "$pending" # install-host's: the setup is still to do
}
run() { # [option]
  rc=0
  (cd "$work/config" && GIT_CONFIG_GLOBAL="$work/gitconfig-signing" "$register" "$@" "$SECRETS" "$url") \
    </dev/null >"$work/out" 2>&1 || rc=$?
}
run_i() { # <answers, one per line> : --interactive, answering its questions
  rc=0
  printf '%b' "$1" | (cd "$work/config" && GIT_CONFIG_GLOBAL="$work/gitconfig-signing" \
    "$register" --interactive "$SECRETS" "$url") >"$work/out" 2>&1 || rc=$?
}
called() { grep -qF -- "$1" "$CALLS"; }
said() { grep -q -- "$1" "$work/out"; }
config_clean_and_locked_to() { # <rev>
  [[ $(git -C "$work/config" status --porcelain) == "?? wip.txt" ]] ||
    fail "$label: ~/.nix-config not as expected: $(git -C "$work/config" status --porcelain)"
  [[ $(git -C "$work/config" show HEAD:flake.lock) == "$1" ]] || fail "$label: lock is not $1"
  git -C "$work/config" show "HEAD:keys/hosts/$host.age" >/dev/null || fail "$label: host key not committed"
}
publish() { # origin gets a new commit from another host
  echo "$1" >"$work/origin/other"
  git -C "$work/origin" add -A
  git -C "$work/origin" commit --quiet -m "$1"
}

label="offline (no YubiKey)"
setup
unset YUBIKEY SOPS_FAIL
run
((rc == 0)) || fail "$label: exit $rc: $(cat "$work/out")"
[[ $(git -C "$SECRETS" rev-parse HEAD) == "$install_rev" ]] || fail "$label: secrets moved"
! grep -q sops-sync "$CALLS" || fail "$label: sops-sync ran"
config_clean_and_locked_to "$install_rev"
[[ $(git -C "$SECRETS" remote get-url origin) == "$url" ]] || fail "$label: origin not added"
said "works offline" || fail "$label: no notice: $(cat "$work/out")"

label="with the YubiKey"
setup
export YUBIKEY=1
run
((rc == 0)) || fail "$label: exit $rc: $(cat "$work/out")"
[[ $(git -C "$SECRETS" rev-parse "install/$host") == "$install_rev" ]] || fail "$label: install commit not kept"
[[ $(git -C "$SECRETS" rev-parse HEAD~1) == "$(git -C "$work/origin" rev-parse HEAD)" ]] ||
  fail "$label: main is not origin/main plus the registration"
[[ $(git -C "$SECRETS" show HEAD:secrets.yaml) == "encrypted for $host" ]] || fail "$label: not re-encrypted"
config_clean_and_locked_to "$(git -C "$SECRETS" rev-parse HEAD)"
said "committed in both repositories" || fail "$label: no notice: $(cat "$work/out")"

label="run again"
before=$(git -C "$SECRETS" rev-parse HEAD)
run
((rc == 0)) || fail "$label: exit $rc: $(cat "$work/out")"
[[ $(git -C "$SECRETS" rev-parse HEAD) == "$before" ]] || fail "$label: new secrets commit"
config_clean_and_locked_to "$before"

label="origin moved on before the push"
publish "another host"
run
((rc == 1)) || fail "$label: exit $rc: $(cat "$work/out")"
said "FAILED (exit 1) during: main has commits origin/main lacks" || fail "$label: step not named: $(cat "$work/out")"
[[ $(git -C "$SECRETS" rev-parse HEAD) == "$before" ]] || fail "$label: main moved"
[[ $(git -C "$SECRETS" rev-parse "install/$host") == "$install_rev" ]] || fail "$label: install branch moved"

label="behind origin: fast-forward"
setup
git -C "$SECRETS" fetch --quiet "$url" "+main:main-origin"
git -C "$SECRETS" checkout --quiet -B main main-origin
config_rev=$(git -C "$SECRETS" rev-parse HEAD)
publish "ahead"
run
((rc == 0)) || fail "$label: exit $rc: $(cat "$work/out")"
[[ $(git -C "$SECRETS" rev-parse HEAD~1) == "$(git -C "$work/origin" rev-parse HEAD)" ]] || fail "$label: not fast-forwarded"
git -C "$SECRETS" merge-base --is-ancestor "$config_rev" HEAD || fail "$label: old main lost"

label="uncommitted changes in the secrets"
setup
echo dirty >"$SECRETS/secrets.yaml"
run
((rc == 1)) || fail "$label: exit $rc"
said "FAILED (exit 1) during: checking that" || fail "$label: step not named: $(cat "$work/out")"
[[ $(cat "$SECRETS/secrets.yaml") == dirty ]] || fail "$label: the change was touched"

label="not in ~/.nix-config"
rc=0
(cd "$work" && "$register" "$SECRETS" "$url") >"$work/out" 2>&1 || rc=$?
((rc == 1)) || fail "$label: exit $rc"
said "run it in ~/.nix-config" || fail "$label: no hint: $(cat "$work/out")"

label="sops-sync fails"
setup
export SOPS_FAIL=1
run
((rc == 1)) || fail "$label: exit $rc"
said "FAILED (exit 1) during: re-encrypting" || fail "$label: step not named: $(cat "$work/out")"
[[ $(git -C "$SECRETS" rev-parse HEAD) == "$install_rev" ]] || fail "$label: main not back on the install commit"
[[ -z $(git -C "$SECRETS" status --porcelain) ]] || fail "$label: secrets left dirty"
config_clean_and_locked_to "$install_rev"
unset SOPS_FAIL
run
((rc == 0)) || fail "$label, run again: exit $rc: $(cat "$work/out")"
config_clean_and_locked_to "$(git -C "$SECRETS" rev-parse HEAD)"

label="the login service (--lock-only) with the YubiKey: locks, does not register"
setup
export YUBIKEY=1
run --lock-only
((rc == 0)) || fail "$label: exit $rc: $(cat "$work/out")"
! called sops-sync || fail "$label: sops-sync ran"
[[ $(git -C "$SECRETS" rev-parse HEAD) == "$install_rev" ]] || fail "$label: secrets moved"
config_clean_and_locked_to "$install_rev"
[[ -e $pending ]] || fail "$label: setup marker removed"

label="--interactive: n at the first question"
setup
config_rev=$(git -C "$work/config" rev-parse HEAD)
run_i 'n\n'
((rc == 1)) || fail "$label: exit $rc: $(cat "$work/out")"
called "systemctl --user start nix-config-checkout.service" || fail "$label: checkout not waited for"
! called sops-sync || fail "$label: sops-sync ran"
[[ $(git -C "$SECRETS" rev-parse HEAD) == "$install_rev" ]] || fail "$label: secrets moved"
[[ $(git -C "$work/config" rev-parse HEAD) == "$config_rev" ]] || fail "$label: ~/.nix-config committed"
[[ -e $pending ]] || fail "$label: setup marker removed"
called "nix-config-setup-reminder" || fail "$label: no reminder"

label="--interactive: register, do not push"
setup
run_i 'y\ny\nn\n'
((rc == 0)) || fail "$label: exit $rc: $(cat "$work/out")"
[[ $(git -C "$SECRETS" rev-parse HEAD~1) == "$(git -C "$work/origin" rev-parse HEAD)" ]] ||
  fail "$label: main is not origin/main plus the registration"
config_clean_and_locked_to "$(git -C "$SECRETS" rev-parse HEAD)"
[[ ! -e $pending ]] || fail "$label: setup marker left"
! called "nix-config-setup-reminder" || fail "$label: reminder after success"
said "git -C ~/.nix-secrets push" || fail "$label: no push hint: $(cat "$work/out")"
[[ $(git -C "$work/config-origin" rev-parse main) != "$(git -C "$work/config" rev-parse HEAD)" ]] ||
  fail "$label: pushed anyway"

label="--interactive: register and push"
setup
run_i 'y\ny\ny\n'
((rc == 0)) || fail "$label: exit $rc: $(cat "$work/out")"
[[ $(git -C "$work/origin" rev-parse HEAD) == "$(git -C "$SECRETS" rev-parse HEAD)" ]] || fail "$label: secrets not pushed"
[[ $(git -C "$work/config-origin" rev-parse main) == "$(git -C "$work/config" rev-parse HEAD)" ]] ||
  fail "$label: ~/.nix-config not pushed"

label="--interactive: the push fails"
setup
rm -rf "$work/config-origin"
run_i 'y\ny\ny\n'
((rc != 0)) || fail "$label: exit $rc: $(cat "$work/out")"
said "during: pushing ~/.nix-config" || fail "$label: step not named: $(cat "$work/out")"
[[ ! -e $pending ]] || fail "$label: setup marker left, though registered"

label="--interactive: the window is closed while re-encrypting"
setup
SOPS_HUP=1 run_i 'y\ny\n'
((rc == 129)) || fail "$label: exit $rc: $(cat "$work/out")"
[[ -z $(git -C "$SECRETS" status --porcelain) ]] || fail "$label: secrets left half re-encrypted"
[[ $(git -C "$SECRETS" rev-parse HEAD) == "$install_rev" ]] || fail "$label: secrets not back on their old main"
[[ -e $pending ]] || fail "$label: setup marker removed"
run_i 'y\ny\nn\n'
((rc == 0)) || fail "$label, run again: exit $rc: $(cat "$work/out")"

label="--interactive: the window is closed at \"Re-encrypt now?\""
setup
rm -f "$work/answers"
mkfifo "$work/answers"
(cd "$work/config" && GIT_CONFIG_GLOBAL="$work/gitconfig-signing" exec "$register" --interactive "$SECRETS" "$url") \
  <"$work/answers" >"$work/out" 2>&1 &
pid=$!
exec 7>"$work/answers"
echo y >&7
for _ in $(seq 100); do
  ! grep -q "Re-encrypt now" "$work/out" || break
  sleep 0.1
done
kill -HUP "$pid"
exec 7>&-
rc=0
wait "$pid" || rc=$?
((rc == 129)) || fail "$label: exit $rc: $(cat "$work/out")"
[[ $(git -C "$SECRETS" rev-parse HEAD) == "$install_rev" ]] || fail "$label: secrets left on GitHub's main"

label="--interactive: no YubiKey"
setup
unset YUBIKEY
run_i 'n\n'
((rc == 1)) || fail "$label: exit $rc: $(cat "$work/out")"
said "No YubiKey" || fail "$label: not said: $(cat "$work/out")"
export YUBIKEY=1

label="--interactive: no network for the checkout"
setup
export CHECKOUT_FAIL=1
run_i 'n\n'
((rc == 1)) || fail "$label: exit $rc: $(cat "$work/out")"
! called sops-sync || fail "$label: went on"
unset CHECKOUT_FAIL

label="--interactive: already running in another window"
setup
exec 8>"$XDG_RUNTIME_DIR/nix-config-register.lock"
flock 8
run_i 'y\ny\ny\n'
exec 8>&-
((rc == 1)) || fail "$label: exit $rc: $(cat "$work/out")"
said "already running" || fail "$label: not said: $(cat "$work/out")"
! called sops-sync || fail "$label: ran anyway"

label="no secrets repository, no YubiKey"
setup
rm -rf "$SECRETS"
unset YUBIKEY
run
((rc == 0)) || fail "$label: exit $rc"
! grep -q "nix " "$CALLS" 2>/dev/null || fail "$label: locked anyway"
said "needs the secrets" || fail "$label: no notice: $(cat "$work/out")"

echo "nix-config-register: all tests passed"
