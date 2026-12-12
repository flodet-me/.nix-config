# shellcheck shell=bash
# Tests for nix-config-register, run while building it (scripts/default.nix).
# usage: register-test.sh <path to nix-config-register>; local repos and
# stubs for nix, gpg and sops-sync only.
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
cat >"$work/bin/sops-sync" <<'STUB'
#!/usr/bin/env bash
echo "sops-sync $*" >>"$CALLS"
[[ $1 == --secrets ]] && echo "encrypted for $(uname -n)" >"$2/secrets.yaml"
[[ -z ${SOPS_FAIL:-} ]] || exit 1 # after writing, as a cancelled PIN can
STUB
# the build sandbox has no /usr/bin/env
sed -i "1s|.*|#!$(command -v bash)|" "$work/bin/"*
chmod +x "$work/bin/"*
export PATH="$work/bin:$PATH" CALLS="$work/calls"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

# GitHub's secrets: history the install has never seen
git init --quiet "$work/origin"
echo published >"$work/origin/secrets.yaml"
git -C "$work/origin" add -A
git -C "$work/origin" commit --quiet -m published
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
  echo key >"$work/config/keys/hosts/$host.age"
  echo wip >"$work/config/wip.txt" # the user's own work: never committed
}
run() {
  rc=0
  (cd "$work/config" && GIT_CONFIG_GLOBAL="$work/gitconfig-signing" "$register" "$SECRETS" "$url") >"$work/out" 2>&1 || rc=$?
}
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

label="no secrets repository, no YubiKey"
setup
rm -rf "$SECRETS"
unset YUBIKEY
run
((rc == 0)) || fail "$label: exit $rc"
! grep -q "nix " "$CALLS" 2>/dev/null || fail "$label: locked anyway"
said "needs the secrets" || fail "$label: no notice: $(cat "$work/out")"

echo "nix-config-register: all tests passed"
