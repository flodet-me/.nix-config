# shellcheck shell=bash
# The project's Check and Gate (CLAUDE.md `## Factory`, docs/testing.md), the
# one copy of both lists. Builds the flake of the current directory, never a
# store copy of it (that would test a stale tree), so run it from the
# repository root. Each step is announced; a failure names it and exits != 0.
#
# usage: check [--jail]   fast: formatting, scripts, sops-encrypted, install-host,
#                         every host evaluated, nix flake check --no-build;
#                         --jail adds the jail VM test
#        check --gate     full (`gate`): nix flake check (builds every check, the
#                         jail VM test too), install-host, every host's toplevel
#        --stub-secrets   (with either) build against ./secrets-stub instead of
#                         the private input `secrets`; on by itself in a jail
#                         ($JAIL), which has no SSH key to fetch it
# Both first require flake.lock to lock `secrets` to its git repository.
# nix itself comes from the system (same version as the store).

usage() {
  echo "usage: check [--jail] [--stub-secrets] | check --gate [--stub-secrets]" >&2
  exit 1
}
gate=false
jail=false
stub=false
[[ -z ${JAIL:-} ]] || stub=true
for arg in "$@"; do
  case "$arg" in
    --gate) gate=true ;;
    --jail) jail=true ;;
    --stub-secrets) stub=true ;;
    *) usage ;;
  esac
done
name=check
if $gate; then name=gate; fi

if [[ ! -f flake.nix ]]; then
  echo "$name: no ./flake.nix in $PWD; run it from the repository root" >&2
  exit 1
fi

phase="starting"
step() {
  phase="$1"
  echo "==> $1" >&2
}
on_exit() {
  local rc=$?
  ((rc == 0)) || echo "$name FAILED (exit $rc) during: $phase" >&2
}
trap on_exit EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

step "detect system"
sys=$(nix eval --impure --raw --expr builtins.currentSystem)

step "flake.lock locks secrets to its repository"
# a lock left by --override-input (a local path) must never be committed
locked=$(nix eval --impure --raw --expr '(builtins.fromJSON (builtins.readFile ./flake.lock)).nodes.secrets.locked.type')
if [[ $locked != git ]]; then
  echo "flake.lock locks the input secrets as '$locked', not git: nix flake update secrets (docs/secrets.md)" >&2
  exit 1
fi

# Every evaluation of the hosts gets these
ovr=()
if $stub; then
  echo "using ./secrets-stub for the input secrets" >&2
  ovr=(--override-input secrets "path:$PWD/secrets-stub")
fi

if $gate; then
  step "nix flake check"
  nix flake check "${ovr[@]}"
  step "build install-host"
  nix build --no-link "${ovr[@]}" .#install-host
  step "list hosts"
  hosts=$(nix eval --raw "${ovr[@]}" .#nixosConfigurations --apply 'cs: toString (builtins.attrNames cs)')
  if [[ -z $hosts ]]; then
    echo "no hosts in nixosConfigurations" >&2
    exit 1
  fi
  for host in $hosts; do
    step "build host $host"
    nix build --no-link "${ovr[@]}" ".#nixosConfigurations.$host.config.system.build.toplevel"
  done
else
  for c in formatting scripts sops-encrypted portable; do
    step "build checks.$sys.$c"
    nix build --no-link "${ovr[@]}" ".#checks.$sys.$c"
  done
  step "build install-host"
  nix build --no-link "${ovr[@]}" .#install-host
  # --no-build evaluates without writing to the store, so a secrets file
  # (fromSecrets: builtins.path) the store does not have yet "is not valid";
  # a plain evaluation of the hosts copies them in
  step "evaluate every host (copies their secrets files into the store)"
  nix eval --json "${ovr[@]}" .#nixosConfigurations \
    --apply 'cs: builtins.mapAttrs (_: c: c.config.system.build.toplevel.drvPath) cs' >/dev/null
  step "nix flake check --no-build"
  nix flake check --no-build "${ovr[@]}"
  if $jail; then
    step "build checks.$sys.jail"
    nix build --no-link "${ovr[@]}" ".#checks.$sys.jail"
  fi
fi
echo "$name passed" >&2
