# The pre-push hook of jail-push's `git push` from the mirror (core.hooksPath,
# a store path; no hook the jail wrote runs): copies the Git LFS objects of the
# pushed commits from the jail repository's git directory (JAIL_PUSH_GITDIR)
# into the mirror, each checked against its oid, then runs git-lfs's pre-push,
# which uploads them before git moves a ref. Args (from git): REMOTE URL;
# stdin: git's ref updates. git-lfs reads the mirror's config and yours, never
# a .lfsconfig: jail-push points the mirror's HEAD at no branch.
die() {
  echo "jail-push: $*" >&2
  exit 1
}
mirror=$(git rev-parse --absolute-git-dir)
updates=$(cat)
# The LFS pointers git-lfs scans for, by plain git (git-lfs's dry run already
# connects to the remote): blobs under 1024 bytes in the pushed commits, not
# in what the remote has (the remote shas known here; the mirror has no
# remote-tracking refs). git-lfs also reads CRLF pointers. "OID SIZE" lines;
# a non-pointer with such lines only adds a lookup.
new=() old=()
while read -r _ lsha _ rsha; do
  [ -n "$lsha" ] || continue
  [[ $lsha =~ ^0+$ ]] || new+=("$lsha")
  ! git cat-file -e "$rsha^{commit}" 2>/dev/null || old+=("^$rsha")
done <<<"$updates"
[ ${#new[@]} -gt 0 ] || exit 0
oids=$(git rev-list --objects --no-object-names "${new[@]}" "${old[@]}" -- |
  git cat-file --batch-check='%(objecttype) %(objectsize) %(objectname)' |
  awk '$1 == "blob" && $2 < 1024 { print $3 }' | git cat-file --batch | tr -d '\r' |
  { LC_ALL=C grep -aoE '^(oid sha256:[0-9a-f]{64}|size [0-9]{1,15})$' || true; } |
  awk '$1 == "oid" { o = substr($2, 8); next } $1 == "size" && o != "" { print o, $2 } { o = "" }' | sort -u) ||
  die "cannot list the LFS objects of the push"
[ -n "$oids" ] || exit 0 # none: no git-lfs, no connection to an LFS server

tmp=
trap '[ -z "$tmp" ] || rm -f -- "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
while read -r oid psize; do
  sub=${oid:0:2}/${oid:2:2}
  dst=$mirror/lfs/objects/$sub/$oid
  if [ -f "$dst" ]; then # copied and checked by an earlier push
    [ "$(stat -c %s "$dst")" = "$psize" ] || die "refusing LFS object $oid: a pointer says $psize bytes, it has $(stat -c %s "$dst")"
    continue
  fi
  # also for a missing one: git-lfs creates it, read-only in the sandbox
  mkdir -p "${dst%/*}" || die "cannot write to $mirror/lfs"
  src=$JAIL_PUSH_GITDIR/lfs/objects/$sub
  # not in the jail (pruned, never fetched): git-lfs fails on it unless the remote has it
  [ -e "$src/$oid" ] || [ -L "$src/$oid" ] || continue
  # the directory as fd 3, checked to be that path (no link on the way, as
  # common.sh's open_gitdir), the object a regular file in it of the pointer's
  # size, not sparse (a huge hole would be written dense), read without
  # following a link or waiting on a FIFO, at most that size (a file swapped in
  # after the stat), its sha256 the oid
  { exec 3<"$src/." && [ "$(readlink /proc/self/fd/3)" = "$src" ]; } || die "refusing LFS object $oid: $src is not a plain directory"
  f=/proc/self/fd/3/$oid
  st=$(stat -c '%s %b %F' "$f" 2>/dev/null) || st=
  read -r size blocks type <<<"$st"
  [ "$type" = "regular file" ] || die "refusing LFS object $oid: $src/$oid is not a regular file"
  [ "$size" = "$psize" ] || die "refusing LFS object $oid: $src/$oid has $size bytes, its pointer says $psize"
  [ $((blocks * 512 + 1048576)) -ge "$size" ] || die "refusing LFS object $oid: $src/$oid is sparse ($size bytes, $((blocks * 512)) allocated)"
  tmp=$(mktemp "$dst.XXXXXX") || die "cannot write to $mirror/lfs"
  dd if="$f" of="$tmp" iflag=nofollow,nonblock,count_bytes bs=1M count=$((size + 1)) status=none &&
    [ "$(stat -c %s "$tmp")" = "$size" ] && [ "$(sha256sum <"$tmp" | cut -c1-64)" = "$oid" ] ||
    die "refusing LFS object $oid: $src/$oid does not have that content"
  mv "$tmp" "$dst" || die "cannot write to $mirror/lfs"
  tmp=
done <<<"$oids"
exec 3<&-

case $2 in
  # a local remote may be one the jail can write: git-lfs writes there sandboxed
  /*) printf '%s\n' "$updates" | @gitSandbox@/bin/jail-git-sandbox git-lfs-pre-push "$2" "$mirror" ;;
  *) printf '%s\n' "$updates" | git lfs pre-push "$@" ;;
esac
