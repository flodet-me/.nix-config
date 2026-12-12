# Git and Git LFS

How git is set up on these machines, and what to do when a repository uses
Git LFS: in a system service, in a Nix flake, with treefmt. This repository
itself has no LFS files.

## Common tasks

- **Put files into LFS:** `git lfs track '*.bin'`, then commit
  `.gitattributes`. The LFS filter is already in your and the system's git
  config.
- **A NixOS service that runs git on an LFS repository:**
  `path = [ pkgs.git pkgs.git-lfs ];` on the unit.
- **A flake with files in LFS:** `inputs.self.lfs = true;` at the top level
  of its `flake.nix`.
- **treefmt in a repository with LFS files:** every `filter=lfs` pattern of
  `.gitattributes` into `excludes` in `treefmt.toml`.
- **List the git aliases:** `git aliases`.

## If something goes wrong

| You see                                                                   | Probable cause                                                      | What to do                                                         |
| ------------------------------------------------------------------------- | ------------------------------------------------------------------- | ------------------------------------------------------------------ |
| A git command in a service fails in the LFS filter                        | `git-lfs` not on the unit's `PATH`; the filter is `required = true` | the unit's `path` (Common tasks)                                   |
| A flake input has the LFS pointer text instead of the file, without error | LFS is off for that fetch                                           | `inputs.self.lfs` in that flake, or `?lfs=1` in the consumer's URL |
| `error: uploading to 'file://…/info/lfs/objects/batch' is not supported`  | Nix cannot use a `file://` LFS remote                               | fetch from an HTTP(S) remote with an LFS server                    |
| treefmt fails on an LFS file no formatter matches, or rewrites one        | an LFS pattern is missing from `excludes`                           | `excludes` (Common tasks)                                          |

## Reference

### Your git config

Home-manager's git (`home/flodet/_shared/components/git`): `gitconfig` there
has your name, the aliases and signed commits (`commit.gpgsign = true` with
the YubiKey's signing subkey, docs/yubikey.md; `commit.verbose` shows the diff
below the message). `delta` is the pager for diff, log, show, blame and
`add -p` (`n`/`N` jump between files). Global ignores: `.direnv/`, `result`,
`result-*`, `.envrc.local`, `*.swp`, `*~`, `.DS_Store`, `.playwright-mcp/`.
command-and-control's agent worktrees
(`~/Projects/command-and-control/.bare/worktrees/agent-*`) commit as "Claude
agent", unsigned.

### Git LFS on these machines

- Workstations: `hosts/_shared/components/git.nix` (`programs.git.lfs`) puts
  the LFS filter into `/etc/gitconfig` with `required = true` (a failing
  filter, such as git-lfs missing from `PATH`, is an error, not a file stored
  or checked out unfiltered). Root, system services and jails get it without
  home-manager's config.
- Your user config: home-manager's git (`home/flodet/_shared/components/git`,
  `programs.git.lfs.enable`) has the same filter.
- System services: the filter, LFS's hooks and its `file://` transfer call
  `git-lfs` by name, so a unit that works on an LFS repository needs it on
  its `path`.
- Jails: LFS works inside as outside ([docs/jail.md](jail.md)); `jail push`
  carries the LFS objects of the pushed commits
  ([ADR 0008](adr/0008-jail-push-lfs.md)).
- Servers (`moon`, `vps`): no system git config and no git-lfs. The only git
  work there is the read-only checkout of this repository that
  `nix-config-checkout` makes at the first boot
  (`hosts/_shared/components/server/nix-config-checkout.nix`, docs/installer.md);
  it needs no LFS.
- Offline remote: a `file://` remote uses git-lfs's standalone file transfer
  (the jail VM test, `pkgs/jail/test.nix`). Nix cannot fetch from it (below).

### Nix flakes with LFS files (Nix 2.35)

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

### Tools that walk files (treefmt)

`on-unmatched = "fatal"` (`treefmt.toml`) fails on a file no formatter
matches. In a repository with LFS files, put every `filter=lfs` pattern of
`.gitattributes` into `treefmt.toml`'s `excludes`, also where a formatter
would match (an `*.svg` or `*.json` in LFS): in a smudged worktree the
formatter would rewrite the content, in a checkout without smudging it sees
the pointer text. This repository has no LFS files; `*.png` is excluded
already.
