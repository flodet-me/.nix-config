# shellcheck shell=bash
# Registers this host in the secrets after an install: run inside the
# ~/.nix-config checkout (the user service's hook after nix-config-checkout,
# or by hand). Idempotent, so a run that stopped is simply run again.
#
# usage: nix-config-register <secrets-dir> <secrets-url>
#   <secrets-dir>  the local secrets repository (flake input `secrets`),
#                  install-host's own repo with one local commit, else cloned
#   <secrets-url>  its GitHub remote, added as origin when missing
#
# 1. Without network or YubiKey: lock the input `secrets` to the local
#    repository and commit ~/.nix-config, so `update` works offline.
# 2. With both (gpg --card-status, git fetch origin): put the published
#    secrets under this host's registration. An install's own commit, unrelated
#    to GitHub's history, stays on the branch install/<host>; main becomes
#    origin/main (fast-forwarded when behind; a main that has its own commits
#    and is behind stops: merge by hand), sops-sync re-encrypts (PIN prompt),
#    both repositories are committed (unsigned): ~/.nix-secrets as sops-sync left it
#    (it must be clean before), ~/.nix-config only flake.lock and the files
#    install-host left (.install-keep). If sops-sync fails, main goes back
#    to where it was. Pushing is left to the user.
# Tools from PATH besides git/coreutils: nix, gpg, sops-sync, notify-send.
# Exit codes: 0 done or deferred (a notification says what is left), 1 a
# step failed (named on stderr; the repositories stay usable, run again).

[[ $# -eq 2 ]] || {
  echo "usage: nix-config-register <secrets-dir> <secrets-url>" >&2
  exit 1
}
secrets=$1
origin=$2
host=$(uname -n)
msg="$host: register sops host key"
publish="push ~/.nix-secrets and ~/.nix-config (docs/secrets.md)"
todo="With network and the YubiKey plugged in: cd ~/.nix-config && nix-config-register; then $publish"

notify() {
  notify-send --app-name=nix-config "$1" "$2" 2>/dev/null || true
  echo "$1: $2"
}
phase=starting
step() {
  phase=$1
  echo "==> $1"
}
on_exit() {
  local rc=$?
  ((rc == 0)) && return
  echo "nix-config-register FAILED (exit $rc) during: $phase" >&2
  notify "nix-config-register failed" "During: $phase. Run it again: cd ~/.nix-config && nix-config-register"
}
trap on_exit EXIT
sgit() { git -C "$secrets" "$@"; }
# Unsigned, like install-host's commits: a signature is one more YubiKey PIN
# prompt per repository, for a commit nobody looked at before
commit_if_changed() { # <git -C dir> [path...]: those paths, else everything
  local dir=$1
  shift
  git -C "$dir" add -A -- "$@"
  git -C "$dir" diff --cached --quiet || git -C "$dir" -c commit.gpgsign=false commit --quiet -m "$msg"
}
yubikey() { gpg --card-status >/dev/null 2>&1; }

[[ -f flake.nix && -d keys/hosts ]] || {
  echo "run it in ~/.nix-config: cd ~/.nix-config && nix-config-register" >&2
  exit 1
}
# what the commit in ~/.nix-config may hold (the lock, install-host's files)
own=()
for path in flake.lock "keys/hosts/$host.age" "hosts/$host"; do
  [[ ! -e $path ]] || own+=("$path")
done

if [[ ! -d $secrets/.git ]]; then
  step "cloning $origin to $secrets"
  if ! { yubikey && git clone --quiet "$origin" "$secrets"; }; then
    phase=finished
    notify "nix-config needs the secrets" "No $secrets and no clone (YubiKey, network). $todo"
    exit 0
  fi
fi
sgit remote get-url origin >/dev/null 2>&1 || sgit remote add origin "$origin"

published=no
step "fetching $origin (YubiKey)"
if yubikey && sgit fetch --quiet origin; then
  step "checking that $secrets has no uncommitted changes"
  [[ -z $(sgit status --porcelain) ]]
  before=$(sgit rev-parse HEAD)
  step "moving $secrets onto origin/main"
  if sgit merge-base --is-ancestor HEAD origin/main; then
    sgit merge --quiet --ff-only origin/main
  elif ! sgit merge-base HEAD origin/main >/dev/null; then
    # install-host's commit: the stick's tree, not GitHub's history; kept,
    # never overwritten (a branch of that name elsewhere stops here)
    [[ $(sgit rev-parse -q --verify "refs/heads/install/$host") == "$before" ]] ||
      sgit branch "install/$host" HEAD
    sgit checkout --quiet -B main origin/main
  elif ! sgit merge-base --is-ancestor origin/main HEAD; then
    step "main has commits origin/main lacks, and origin/main moved on: merge or rebase it by hand"
    false
  fi
  step "re-encrypting for this host (sops-sync, PIN prompt)"
  if sops-sync --secrets "$secrets" --allow-host "$host"; then
    step "committing $secrets"
    commit_if_changed "$secrets"
    published=yes
  else
    # back to the commit ~/.nix-config can lock offline, not GitHub's
    # (not encrypted for this host yet)
    sgit reset --quiet --hard
    sgit checkout --quiet -B main "$before"
    published=failed
  fi
else
  echo "no YubiKey or no network: $secrets stays as it is"
fi

step "locking the input secrets to $secrets"
nix flake update secrets
step "committing ~/.nix-config"
commit_if_changed . "${own[@]}"
if [[ $published == failed ]]; then
  step "re-encrypting for this host (sops-sync failed; $secrets back on its old main, ~/.nix-config locked to it)"
  exit 1
fi
phase=finished

if [[ $published == yes ]]; then
  notify "nix-config is ready" "Registration of $host committed in both repositories. Then: $publish"
else
  notify "nix-config works offline" "Locked to the local secrets; do not push ~/.nix-config before this ran with the YubiKey (its lock names a commit only here). $todo"
fi
