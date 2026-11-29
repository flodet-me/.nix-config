# shellcheck shell=bash
# Usage: fmt-pipe <filter command...> -- <files...>; the filter reads stdin and
# writes stdout. treefmt counts every rewrite as a change: a file is replaced
# only when the filter's output differs.
cmd=()
while (($#)) && [[ $1 != -- ]]; do
  cmd+=("$1")
  shift
done
(($#)) || {
  echo "usage: fmt-pipe <filter command...> -- <files...>" >&2
  exit 2
}
shift
out=$(mktemp)
trap 'rm -f "$out"' EXIT
for f in "$@"; do
  "${cmd[@]}" <"$f" >"$out" || {
    echo "fmt-pipe: ${cmd[*]} failed on $f" >&2
    exit 1
  }
  cmp -s "$out" "$f" || cat "$out" >"$f"
done
