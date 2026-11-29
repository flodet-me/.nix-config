# 0008: jail push carries Git LFS objects, copied and checked outside the jail

Date: 2026-11-29. Status: accepted, implemented in `pkgs/jail`
([docs/jail.md](../jail.md), jail push; goal G-17).

## Context

`jail push` (ADR 0001) fetches the jail repository's branches into a mirror
outside the jail and pushes from there, without running git in the
repository. A commit with a Git LFS file holds a pointer; the object lies in
the jail's `.git/lfs/objects`, which the jail writes, as it writes the
branches. Before this, the remote got pointers without objects. git-lfs
normally uploads them from its `pre-push` hook, which the push from the
mirror never ran.

What the jail controls and git-lfs 3.8 would trust:

- `.git/lfs/objects/<aa>/<bb>/<oid>`: any file, a link to a host file, a
  directory link, a FIFO, the wrong content.
- `.lfsconfig` on a branch: in a bare repository git-lfs reads it from
  `HEAD:.lfsconfig` (`git/config.go`, `Sources`), and the mirror's HEAD named
  the jail's `main`. Its safe keys include `lfs.url`, `lfs.pushurl`,
  `remote.<name>.lfsurl` and `lfs.allowincompletepush`: a jail could send the
  upload to another endpoint, with your credentials, or to a `file://` path on
  the host, or allow a push with missing objects. Checked:
  `git lfs env` in a bare repository whose HEAD branch has `lfs.url =
file:///…/elsewhere.git` prints that endpoint; with HEAD on no branch the
  remote's.
- A local remote inside the repository (allowed, its hooks run sandboxed): its
  config (`lfs.storage`) and links in it direct where git-lfs's `file://`
  transfer writes (`lfshttp/standalone`), and git-lfs hard-links the source
  object into it.

## Options

1. Reimplement the upload (batch API over HTTPS and SSH): much code, a second
   LFS client to keep right.
2. `git lfs push origin <refs>` from the mirror: the refs and the range would
   have to be derived from arbitrary `git push` arguments.
3. git-lfs's own `pre-push` as the mirror push's hook, with the objects copied
   in before it.

## Decision

Option 3. `jail-push` runs `git -c core.hooksPath=<store path> push`; the only
hook there, `pre-push` (`jail-push-lfs`), is a store file, not one the jail
wrote. Git hands it the exact ref updates; it

1. lists the LFS pointers in the pushed commits with plain git (blobs under
   1024 bytes reachable from the new shas, not from the remote shas the mirror
   has: git-lfs's own range), and stops if there are none, so a push without
   LFS makes no extra connection (`git lfs pre-push --dry-run` was tried
   first: over SSH it runs `git-upload-pack` and `git-lfs-transfer` even for a
   repository without LFS, each a possible key touch);
2. copies each object not yet in the mirror from the jail: the directory
   opened once and checked to be that path (no link on the way, as
   `open_gitdir`), the object a regular file in it of the pointer's size and
   not sparse (allocated blocks at most 1 MiB short of the size: a hole copied
   dense would fill the disk; real LFS objects are written in full, and
   btrfs and ext4 report uncompressed blocks), read without following a link
   or waiting on a FIFO and at most that size plus one byte, its sha256 equal
   to the oid, else the push stops; pointers with CRLF line ends count, as
   git-lfs reads them;
   an object absent in the jail is skipped (pruned or never fetched), and
   git-lfs then fails on it, naming path and oid, unless the remote has it
   (for an LFS server, which git-lfs asks; a local path's `file://` transfer
   does not ask: there it fails, checked in a scratch run);
3. runs `git lfs pre-push`: on the host with your git config and SSH for
   `ssh://`, `https://` and scp-like URLs; for a local path in
   `jail-git-sandbox` (bwrap, the remote bound read-write, the mirror
   read-only, no home, no system config, no network), as `git-receive-pack`
   runs.

A failing hook stops the push before any ref moves (objects before refs, as
git-lfs does). `jail-push` points the mirror's HEAD at `refs/jail-push/none`
on every push, so no branch's `.lfsconfig` (or attributes) applies; git-lfs
reads only the mirror's config, written by the host and git-lfs, and yours.
Overriding the keys instead (`-c lfs.url=…`) would need every key git-lfs
honours from `.lfsconfig` (`lfs.url`, `lfs.pushurl`, `remote.<name>.lfsurl`,
`lfs.allowincompletepush`, …) and the endpoint git-lfs derives, kept in step
with git-lfs; refusing a `.lfsconfig` would refuse ordinary repositories. With
no HEAD there is no `.lfsconfig` to read, whatever its keys.

A HEAD in the arguments (`jail push DIR HEAD`) is refused with "name the
branch": the mirror's HEAD is no branch, and git's own "src refspec HEAD does
not match any" would not say why.

## Consequences

- The mirror keeps a copy of every pushed LFS object (`mirror.git/lfs`),
  checked once; `jail reset --all` removes it with the mirror.
- The copy is bounded by the size of a file the jail wrote in full: its own
  disk use, doubled; a file swapped in after the check (a FIFO, a sparse file)
  is read at most to that size, then fails the size or hash check, and the
  partial copy is removed (also on an interrupt).
- An object on a filesystem that reports compressed blocks (ZFS with
  compression) can look sparse and is refused; the jail's repositories are on
  the workstations' btrfs.
- A local remote the jail can write gets objects only inside it; links or
  `lfs.storage` there reach nothing outside the sandbox.
- `jail push … --no-verify` skips the hook, so also the LFS objects.
- Tested in the jail VM test for a local remote only, plus that a push over
  SSH without LFS objects starts no git-lfs; the LFS upload over SSH and HTTPS
  is git-lfs's normal pre-push on the host, not tested here.

Decided by: agent
