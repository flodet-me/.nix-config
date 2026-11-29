# Git and Git LFS

## Git LFS on these machines

- Workstations: `hosts/_shared/components/git.nix` (`programs.git.lfs`) puts
  the LFS filter into `/etc/gitconfig` with `required = true` (a failing
  filter, such as git-lfs missing from `PATH`, is an error, not a file stored
  or checked out unfiltered). Root, system services and jails get it without
  home-manager's config.
- Your user config: home-manager's git (`home/flodet/_shared/components/git`,
  `programs.git.lfs.enable`) has the same filter.
- System services: the filter, LFS's hooks and its `file://` transfer call
  `git-lfs` by name, so a unit that works on an LFS repository needs
  `path = [ pkgs.git pkgs.git-lfs ];`.
- Jails: LFS works inside as outside ([docs/jail.md](jail.md)); `jail push`
  carries the LFS objects of the pushed commits
  ([ADR 0008](adr/0008-jail-push-lfs.md)).
- Servers (`moon`, `vps`): no system git config and no git-lfs; no git work
  happens there.
- Offline remote: a `file://` remote uses git-lfs's standalone file transfer
  (the jail VM test, `pkgs/jail/test.nix`). Nix cannot fetch from it (below).

## Nix flakes with LFS files (Nix 2.35)

- A local checkout (`nix eval .`, `nix build .`, `nix develop`, direnv's
  `use flake`) sees the content when the worktree is dirty. Clean, it sees the
  content too; with `inputs.self.lfs = true` Nix then downloads the objects
  itself from the LFS server of `origin`, so a clean checkout needs that
  server reachable (a `file://` origin fails, below).
- A flake fetched from a commit (an input, `git+https://…?rev=…`) sees each
  LFS file as its pointer text, without an error, unless LFS is on:
  - the flake declares it for every consumer, at the top level of `flake.nix`:
    `inputs.self.lfs = true;` (the consumer's `flake.lock` records `lfs=1`);
  - or the consumer asks: `?lfs=1` in the URL
    (`git+https://host/repo.git?lfs=1`), or `lfs = true;` in an input's
    attribute form (`{ type = "git"; url = "…"; lfs = true; }`).
- Nix has its own LFS client (the HTTP batch API at the remote's URL plus
  `/info/lfs`), not git-lfs. A `file://` LFS remote fails:
  `error: uploading to 'file://…/info/lfs/objects/batch' is not supported`.

## Tools that walk files (treefmt)

`on-unmatched = "fatal"` (`treefmt.toml`) fails on a file no formatter
matches. In a repository with LFS files, put every `filter=lfs` pattern of
`.gitattributes` into `treefmt.toml`'s `excludes`, also where a formatter
would match (an `*.svg` or `*.json` in LFS): in a smudged worktree the
formatter would rewrite the content, in a checkout without smudging it sees
the pointer text. This repository has no LFS files; `*.png` is excluded
already.
