# shellcheck shell=bash
# Tests that the age keys age-keygen makes work with the sops that sops-sync
# runs, run while building it (scripts/default.nix): a post-quantum key (the
# default since age 1.4) and a classic X25519 key as recipients of one file,
# each decrypting it on its own (as sops-install-secrets does at boot).
# Throwaway keys in a temporary folder.
# usage: age-test.sh
set -euo pipefail
work=$(mktemp -d)
cd "$work"
fail() {
  echo "FAIL: $*" >&2
  exit 1
}
age-keygen -o pq.txt 2>/dev/null
age-keygen -pq=false -o x.txt 2>/dev/null
pq=$(age-keygen -y pq.txt)
x=$(age-keygen -y x.txt)
[[ $pq == age1pq1* ]] || fail "age-keygen's default is not a post-quantum key: ${pq:0:12}..."
[[ $x != age1pq1* ]] || fail "-pq=false made a post-quantum key"
echo "post-quantum public key: ${#pq} characters"
echo 'a: secret' >s.yaml
sops encrypt --age "$x,$pq" --in-place s.yaml || fail "sops could not encrypt to both keys"
for k in x.txt pq.txt; do
  out=$(env -u SOPS_AGE_KEY HOME=/nonexistent SOPS_AGE_KEY_FILE="$k" sops decrypt --extract '["a"]' s.yaml) ||
    fail "$k can not decrypt"
  [[ $out == secret ]] || fail "$k decrypted to: $out"
done
echo "sops age tests passed"
