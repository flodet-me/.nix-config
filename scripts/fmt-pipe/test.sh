# shellcheck shell=bash
# Tests for fmt-pipe, run while building it (scripts/default.nix).
# usage: test.sh <path to fmt-pipe>
set -euo pipefail
pipe="$1"
work=$(mktemp -d)
cd "$work"
fail() {
  echo "FAIL: $*" >&2
  exit 1
}
# shellcheck disable=SC1003,SC2016 # sed's script, as treefmt.toml passes it
ws=(sed -e 's/[[:space:]]*$//' -e '$a\')

# A file the filter changes is rewritten
printf 'a  \nb\t\r\nc' >dirty
"$pipe" "${ws[@]}" -- dirty
[[ $(cat -A dirty) == $'a$\nb$\nc$' ]] || fail "dirty: got $(cat -A dirty)"

# A file the filter leaves as it is is not written (treefmt sees no change)
printf 'a\nb\n' >clean
touch -d @0 clean
"$pipe" "${ws[@]}" -- clean
[[ $(stat -c %Y clean) == 0 ]] || fail "clean: rewritten"

# An empty file stays empty (no final newline added) and is not written
: >empty
touch -d @0 empty
"$pipe" "${ws[@]}" -- empty
[[ ! -s empty && $(stat -c %Y empty) == 0 ]] || fail "empty: got $(cat -A empty), mtime $(stat -c %Y empty)"

# A failing filter fails and leaves the file
printf 'x \n' >kept
rc=0
"$pipe" false -- kept 2>err || rc=$?
((rc != 0)) || fail "failing filter: exited 0"
grep -q kept err || fail "failing filter: file not named: $(cat err)"
[[ $(cat kept) == 'x ' ]] || fail "failing filter: file changed"

# Without -- : usage
rc=0
"$pipe" sed 2>/dev/null || rc=$?
((rc == 2)) || fail "no --: exited $rc"
echo "fmt-pipe tests passed"
