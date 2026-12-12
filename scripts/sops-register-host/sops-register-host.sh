# shellcheck shell=bash
# Adds or replaces a host's age key (keys/hosts/<host>.age, by host name, so a
# reinstall replaces the old key) and runs sops-sync: .sops.yaml is regenerated
# and the secrets the host may read (by its host.role) are re-encrypted with the
# YubiKey. Used directly, by install-host and by provision-server.
#
# usage: sops-register-host [--repo DIR] [--secrets DIR] [--verify-key KEYFILE] <host> <age-pubkey>

usage() {
  cat >&2 <<'EOF'
usage: sops-register-host [--repo DIR] [--secrets DIR] [--verify-key KEYFILE] <host> <age-pubkey>
  --repo DIR          repo checkout (default: the git repo of the current dir)
  --secrets DIR       secrets repo checkout (default: ~/.nix-secrets)
  --verify-key FILE   private key of the host: check it decrypts its files
EOF
  exit 1
}

repo=""
secrets="$HOME/.nix-secrets"
verify_key=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo)
      repo="$2"
      shift 2
      ;;
    --secrets)
      secrets="$2"
      shift 2
      ;;
    --verify-key)
      verify_key="$2"
      shift 2
      ;;
    -h | --help) usage ;;
    *) break ;;
  esac
done
[[ $# -eq 2 ]] || usage
host="$1"
pubkey="$2"
[[ $host =~ ^[a-z0-9-]+$ ]] || {
  echo "invalid host name: $host" >&2
  exit 1
}
# X25519 (age1 + 58) or post-quantum hybrid (age1pq1..., age-keygen's default since age 1.4)
[[ $pubkey =~ ^age1([a-z0-9]{58}|pq1[02-9ac-hj-np-z]+)$ ]] || {
  echo "not an age public key: $pubkey" >&2
  exit 1
}
# before the cd below: the key path is relative to where it was started from
[[ -z $verify_key ]] || verify_key=$(realpath "$verify_key")
secrets=$(realpath -m -- "$secrets")
cd "${repo:-$(git rev-parse --show-toplevel)}" || exit 1

echo "$pubkey" >"keys/hosts/$host.age"
if [[ -n $verify_key ]]; then
  sops-sync --secrets "$secrets" --verify "$host" "$verify_key"
else
  sops-sync --secrets "$secrets"
fi
