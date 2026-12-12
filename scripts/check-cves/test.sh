# shellcheck shell=bash
# Tests for check-cves, run while building it (scripts/default.nix). Runs the
# script's source (its runtime vulnix would shadow the stub) under the same
# strict options writeShellApplication adds. Stubs: nix (hosts, builds) and
# vulnix ($VULNIX_RC, $VULNIX_OUT), so nothing is built or downloaded.
# usage: test.sh <path to check-cves.sh>
set -euo pipefail
src="$1"
work=$(mktemp -d)
mkdir "$work/bin" "$work/repo"
touch "$work/repo/flake.nix"
cat >"$work/bin/nix" <<STUB
#!$BASH
case "\$*" in
  *builtins.currentSystem*) printf x86_64-linux ;;
  *nixosConfigurations*--apply*) [[ -z \${NIX_EVAL_FAIL:-} ]] || exit 1; printf '["h1"]' ;;
  build*) echo /nix/store/fake-toplevel ;;
esac
STUB
cat >"$work/bin/vulnix" <<STUB
#!$BASH
printf '%s' "\$VULNIX_OUT"
exit "\$VULNIX_RC"
STUB
cat >"$work/bin/git" <<STUB
#!$BASH
echo "$work/repo"
STUB
chmod +x "$work/bin/"*
export PATH="$work/bin:$PATH"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}
# run: rc and output (stdout+stderr) of one run over all hosts
run() {
  rc=0
  (cd "$work/repo" && bash -o errexit -o nounset -o pipefail "$src") >"$work/out" 2>&1 || rc=$?
}
said() { grep -qE -- "$1" "$work/out"; }

cve='[{"pname":"openssl","version":"3.0","affected_by":["CVE-1"],"cvssv3_basescore":{"CVE-1":9.8}}]'

# Clean scan: exit 0
VULNIX_RC=0 VULNIX_OUT='[]' run
((rc == 0)) || fail "clean scan exited $rc: $(cat "$work/out")"
said "No CVEs with CVSS >= 7 in: h1" || fail "clean scan: no summary: $(cat "$work/out")"

# A CVE above the threshold (vulnix exits 2 with a report): exit 1, named
VULNIX_RC=2 VULNIX_OUT="$cve" run
((rc == 1)) || fail "CVE found: exited $rc"
said "openssl 3.0.*CVE-1" || fail "CVE found: not listed: $(cat "$work/out")"

# vulnix failed (also exit 2, no JSON): not a clean scan
VULNIX_RC=2 VULNIX_OUT='' run
((rc != 0)) || fail "vulnix crash: exited 0"
said "no scan for h1" || fail "vulnix crash: not named: $(cat "$work/out")"
! said "No CVEs" || fail "vulnix crash: reported as clean"

# Host list failed to evaluate: not a clean scan of no hosts
NIX_EVAL_FAIL=1 VULNIX_RC=0 VULNIX_OUT='[]' run
((rc != 0)) || fail "failed host list: exited 0"
! said "No CVEs" || fail "failed host list: reported as clean"

echo "check-cves tests passed"
