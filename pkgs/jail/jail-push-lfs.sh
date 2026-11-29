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
# what git-lfs would upload ("push OID => PATH"), lock checks off: no server asked
oids=$(printf '%s\n' "$updates" | git -c lfs.locksverify=false lfs pre-push --dry-run "$@" |
  awk '$2 ~ /^[0-9a-f]{64}$/ { print $2 }' | sort -u) || die "cannot list the LFS objects of the push"
[ -n "$oids" ] || exit 0 # none: no connection to an LFS server

for oid in $oids; do
  sub=${oid:0:2}/${oid:2:2}
  dst=$mirror/lfs/objects/$sub/$oid
  [ ! -f "$dst" ] || continue # copied and checked by an earlier push
  # also for a missing one: git-lfs creates it, read-only in the sandbox
  mkdir -p "${dst%/*}" || die "cannot write to $mirror/lfs"
  src=$JAIL_PUSH_GITDIR/lfs/objects/$sub
  # not in the jail (pruned, never fetched): git-lfs fails on it unless the remote has it
  [ -e "$src/$oid" ] || [ -L "$src/$oid" ] || continue
  # the directory as fd 3, checked to be that path (no link on the way, as
  # common.sh's open_gitdir), the object a regular file in it, read without
  # following a link or waiting on a FIFO
  { exec 3<"$src/." && [ "$(readlink /proc/self/fd/3)" = "$src" ]; } || die "refusing LFS object $oid: $src is not a plain directory"
  tmp=$(mktemp "$dst.XXXXXX") || die "cannot write to $mirror/lfs"
  f=/proc/self/fd/3/$oid
  if [ -f "$f" ] && [ ! -L "$f" ] && dd if="$f" of="$tmp" iflag=nofollow,nonblock bs=1M status=none &&
    [ "$(sha256sum <"$tmp" | cut -c1-64)" = "$oid" ]; then
    mv "$tmp" "$dst"
  else
    rm -f "$tmp"
    die "refusing LFS object $oid: $src/$oid is not a regular file with that content"
  fi
done
exec 3<&-

case $2 in
  # a local remote may be one the jail can write: git-lfs writes there sandboxed
  /*) printf '%s\n' "$updates" | @gitSandbox@/bin/jail-git-sandbox git-lfs-pre-push "$2" "$mirror" ;;
  *) printf '%s\n' "$updates" | git lfs pre-push "$@" ;;
esac
