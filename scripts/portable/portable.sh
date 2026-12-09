# shellcheck shell=bash
# portable: write the portable agent configs (packages.portable-tree: opencode's
# and pi's global config as plain files) into portable/ of the repository,
# replacing portable/opencode, portable/pi and portable/VERSIONS;
# portable/README.md stays.
# Usage: nix run .#portable   (from the repository root; no arguments)
# Input: none; the built packages.portable-tree is written in (@tree@).
# Effects: portable/opencode, portable/pi and portable/VERSIONS replaced; commit them with the
# change that caused them (checks.portable fails while they differ).
# Exit codes: 0 written; 1 not in the repository root or a step failed (named).
set -euo pipefail
tree=@tree@
step() {
  echo "==> $*"
}
fail() {
  echo "portable FAILED: $*" >&2
  exit 1
}
[ -f flake.nix ] && [ -f portable/README.md ] ||
  fail "run it from the repository root (no flake.nix and portable/README.md here)"
for dir in opencode pi; do
  step "portable/$dir"
  rm -rf "portable/$dir" || fail "removing portable/$dir"
  cp -r --no-preserve=mode "$tree/$dir" "portable/$dir" || fail "copying $tree/$dir"
done
step "portable/VERSIONS"
cp --no-preserve=mode "$tree/VERSIONS" portable/VERSIONS || fail "copying $tree/VERSIONS"
step "done: git add portable"
