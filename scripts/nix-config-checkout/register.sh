# shellcheck shell=bash
# Registers this host in the secrets after an install: run inside the
# ~/.nix-config checkout. Idempotent, so a run that stopped is simply run again.
#
# usage: nix-config-register [--lock-only | --interactive] <secrets-dir> <secrets-url>
#   --lock-only    only step 1 (the user service's hook after nix-config-checkout)
#   --interactive  the setup window at the first login: waits for the
#                  checkout (user unit nix-config-checkout), explains every
#                  step and asks before each YubiKey use, offers to push, and
#                  removes the setup marker
#                  ($XDG_STATE_HOME/nix-config/setup-pending, from install-host)
#                  once registered; while it is there, a run that stops
#                  starts the reminder (user unit nix-config-setup-reminder)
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
#    to where it was. Pushing is left to the user (--interactive offers it).
# One run at a time ($XDG_RUNTIME_DIR/nix-config-register.lock): a second
# --interactive stops, the others wait.
# Tools from PATH besides git/coreutils: nix, gpg, sops-sync, notify-send,
# flock, systemctl (--interactive).
# Exit codes: 0 done or deferred (a notification says what is left; with
# --interactive: registered), else a step failed or was declined (named on
# stderr; the repositories stay usable, run again).

mode=full
case ${1:-} in
  --lock-only | --interactive) mode=${1#--} && shift ;;
esac
[[ $# -eq 2 ]] || {
  echo "usage: nix-config-register [--lock-only | --interactive] <secrets-dir> <secrets-url>" >&2
  exit 1
}
secrets=$1
origin=$2
host=$(uname -n)
msg="$host: register sops host key"
pending="${XDG_STATE_HOME:-$HOME/.local/state}/nix-config/setup-pending"
again="cd ~/.nix-config && nix-config-register --interactive"
push_cmd="git -C ~/.nix-secrets push origin main && git -C ~/.nix-config push origin main"
publish="push ~/.nix-secrets and ~/.nix-config (docs/secrets.md)"
todo="With network and the YubiKey plugged in: $again"

notify() {
  [[ $mode == interactive ]] || notify-send --app-name=nix-config "$1" "$2" 2>/dev/null || true
  echo "$1: $2"
}
phase=starting
step() {
  phase=$1
  echo "==> $1"
}
# back to the commit ~/.nix-config can lock offline, not GitHub's (not
# encrypted for this host yet): from moving main until its commit, on any stop
restore=no
restore_secrets() {
  sgit reset --quiet --hard
  sgit checkout --quiet -B main "$before"
  restore=no
}
on_exit() {
  local rc=$?
  [[ $restore == no ]] || restore_secrets
  if ((rc != 0)); then
    echo "nix-config-register FAILED (exit $rc) during: $phase" >&2
    notify "nix-config-register failed" "During: $phase. Run it again: $again"
  fi
  [[ $mode == interactive ]] || return 0
  # kgx closes the window with the command: let the output be read first
  read -r -p "Press Enter to close. " _ || true
  [[ ! -e $pending ]] || systemctl --user start --no-block nix-config-setup-reminder.service 2>/dev/null || true
}
trap on_exit EXIT
trap 'exit 129' HUP # the window was closed: still report and remind
# confirm <question>: true on y; no, or no answer (closed input), is false
confirm() {
  local answer=""
  read -r -p "$1 [y/N] " answer || true
  [[ $answer == [yY]* ]]
}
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
need_yubikey() {
  until yubikey; do
    echo "No YubiKey found (gpg --card-status)."
    confirm "Plug it in. Try again?" || {
      step "waiting for the YubiKey"
      exit 1
    }
  done
}

if [[ $mode == interactive ]]; then
  cat <<EOF
Set up $host: register it in the secrets, so it can read them.
  1. ~/.nix-config becomes a git checkout of GitHub's main (network, no PIN).
  2. The secrets are fetched from GitHub (the YubiKey logs you in: PIN).
  3. They are re-encrypted so $host can read them (the YubiKey decrypts: PIN).
  4. Both repositories are committed (unsigned, no PIN); you may push them.
Each step asks first. Stopping is safe: run it again with
  $again
Step by step: ~/.nix-config/docs/installer.md, "3. First boot".

EOF
  step "making ~/.nix-config a git checkout (network, no PIN)"
  # also waits for the login service, if it is still at it
  until systemctl --user start nix-config-checkout.service; do
    echo "That failed (journalctl --user -u nix-config-checkout): no network yet?"
    confirm "Connect to the network. Try again?" || exit 1
  done
  cd "$PWD" # the checkout replaced the folder this started in
  [[ -e .git ]]
fi

[[ -f flake.nix && -d keys/hosts ]] || {
  echo "run it in ~/.nix-config: $again" >&2
  exit 1
}
mkdir -p "${XDG_RUNTIME_DIR:-/tmp}"
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/nix-config-register.lock"
if [[ $mode == interactive ]]; then
  flock -n 9 || {
    step "starting: it is already running in another window"
    exit 1
  }
else
  flock 9
fi
# what the commit in ~/.nix-config may hold (the lock, install-host's files)
own=()
for path in flake.lock "keys/hosts/$host.age" "hosts/$host"; do
  [[ ! -e $path ]] || own+=("$path")
done

if [[ ! -d $secrets/.git ]]; then
  if [[ $mode == lock-only ]]; then
    phase=finished
    echo "No $secrets yet: nothing to lock to. $todo"
    exit 0
  elif [[ $mode == interactive ]]; then
    need_yubikey
    echo "Next: clone the secrets from GitHub to $secrets. The YubiKey logs you in: enter its PIN if asked."
    confirm "Clone now?" || exit 1
  fi
  step "cloning $origin to $secrets"
  if ! { yubikey && git clone --quiet "$origin" "$secrets"; }; then
    [[ $mode == full ]] || exit 1
    phase=finished
    notify "nix-config needs the secrets" "No $secrets and no clone (YubiKey, network). $todo"
    exit 0
  fi
fi
sgit remote get-url origin >/dev/null 2>&1 || sgit remote add origin "$origin"

fetched=no
if [[ $mode == lock-only ]]; then
  echo "Registering is left to the setup window ($again)."
elif [[ $mode == interactive ]]; then
  need_yubikey
  echo "Next: fetch the secrets from GitHub. The YubiKey logs you in: enter its PIN if asked."
  confirm "Fetch now?" || {
    step "fetching $origin: declined"
    exit 1
  }
  step "fetching $origin (YubiKey)"
  sgit fetch --quiet origin
  fetched=yes
else
  step "fetching $origin (YubiKey)"
  if yubikey && sgit fetch --quiet origin; then fetched=yes; fi
fi

published=no
if [[ $fetched == yes ]]; then
  step "checking that $secrets has no uncommitted changes"
  [[ -z $(sgit status --porcelain) ]]
  before=$(sgit rev-parse HEAD)
  restore=yes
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
  reencrypt=yes
  if [[ $mode == interactive ]]; then
    echo "Next: re-encrypt the secrets so $host can read them. The YubiKey decrypts them first: enter its PIN if asked."
    echo "Access for anything besides this host's new key is listed and asked about."
    confirm "Re-encrypt now?" || reencrypt=no
  fi
  step "re-encrypting for this host (sops-sync, PIN prompt)"
  if [[ $reencrypt == yes ]] && sops-sync --secrets "$secrets" --allow-host "$host"; then
    step "committing $secrets"
    commit_if_changed "$secrets"
    restore=no
    published=yes
  else
    restore_secrets
    published=failed
  fi
elif [[ $mode == full ]]; then
  echo "no YubiKey or no network: $secrets stays as it is"
fi

step "locking the input secrets to $secrets"
nix flake update secrets
step "committing ~/.nix-config"
commit_if_changed . "${own[@]}"
if [[ $published == failed ]]; then
  step "re-encrypting for this host (not done; $secrets back on its old main, ~/.nix-config locked to it)"
  exit 1
fi

if [[ $published == yes && $mode == interactive ]]; then
  rm -f "$pending"
  echo
  echo "Registered. The two new commits:"
  sgit log -1 --stat --format='~/.nix-secrets: %h %s'
  git log -1 --stat --format='~/.nix-config:  %h %s'
  echo
  echo "Next: push both to GitHub, ~/.nix-secrets first. The YubiKey logs you in: enter its PIN if asked."
  if confirm "Push now?"; then
    step "pushing $secrets"
    sgit push --quiet origin main
    step "pushing ~/.nix-config"
    git push --quiet origin main
    echo "Pushed."
  else
    echo "Not pushed. Later: $push_cmd"
  fi
  echo "Done. What is left: ~/NEXT-STEPS.txt (on the laptop: Secure Boot)."
fi
phase=finished

if [[ $published == yes ]]; then
  [[ $mode == interactive ]] || notify "nix-config is ready" "Registration of $host committed in both repositories. Then: $publish"
elif [[ $mode == full ]]; then
  notify "nix-config works offline" "Locked to the local secrets; do not push ~/.nix-config before this ran with the YubiKey (its lock names a commit only here). $todo"
fi
