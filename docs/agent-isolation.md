# Agent isolation

Coding agents (Claude Code, Codex, opencode) may change anything in this
repository, and code they start may try to read or run more. Two things
contain that: the **repository jail** (one sandbox per repository, for you
and the agents) and the **review before switch** (`update` shows you what
changed before anything goes live).

Status: design agreed; steps 1 to 3 implemented (step 2:
[jail.md](jail.md)). Findings verified on `desktop` on 2026-11-27. Decision:
[ADR 0001](adr/0001-repository-jail.md).

## Common tasks

**Apply a change an agent made** (on this machine):

1. Open a terminal **outside** `~/.nix-config`, for example in `~`.
   (Inside it, direnv has already run the repository's `.envrc` and
   `shell.nix` before any review.)
2. Run:
   ```sh
   update
   ```
   It builds this machine's system from a store copy of the repository and
   prints nix's build output, then the review: revisions, `flake.lock`
   inputs, changed files, a `!!` list if anything is unusual, the full diff,
   and the lists again ("What the review prints" below).
3. Read the diff. Lines starting with `!!` need a close look (links, special
   files, mode changes, NUL bytes, inputs that point at this machine).
4. Then `== Switch: the reviewed build /nix/store/... ==` follows, nh shows
   its package diff and asks `Apply the config?` (default no). Type `y` to
   switch to exactly the build you reviewed, or press Enter to stop.

Other commands:

```sh
switch-review                      # the review only, never switches
switch-review --dirs OLD NEW       # only compare two source trees
jail ~/Projects/foo                # open a repository in its jail (pkgs/jail/README.md)
```

## If something goes wrong

A failed review always ends with
`switch-review FAILED (exit N) during: <step>; nothing was switched`. Scroll
up for the real error. Nothing changed; fix the cause and run `update` again.

| You see                                                                                                    | Probable cause                                                                                | What to do                                                                                           |
| ---------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------- |
| `FAILED ... during: building <host> from /nix/store/...`                                                   | the configuration does not evaluate or build                                                  | read nix's error above, fix it, run `update` again                                                   |
| `FAILED ... during: copying <flake> into the store (nix flake prefetch)`                                   | the flake path is wrong or not a flake                                                        | check that `~/.nix-config` is the git checkout                                                       |
| `switch-review: neither NH_OS_FLAKE nor NH_FLAKE is set (programs.nh.flake)`                               | not a workstation (only they set `programs.nh.flake`, which sets `NH_FLAKE`), or an old shell | open a new login shell; on a server deploy with `--target-host` instead                              |
| `<host> is not this machine (<this>); a --target-host deploy is not covered.`                              | you named another host                                                                        | servers are deployed with `nixos-rebuild ... --target-host`, without this review                     |
| `switch-review: the new system ... has no flake-source (not a workstation?)`                               | the host is a server, which carries no copy of the repository                                 | as above                                                                                             |
| `switch-review: .../flake-source -> ... is not the reviewed /nix/store/...`                                | something in the change retargets the `flake-source` link                                     | do not switch; find what sets `flake-source` in the change                                           |
| `the running system's flake-source -> ... is not an existing top-level /nix/store/<hash>-source directory` | the running system's link was retargeted or points nowhere                                    | do not trust the running system's record; review the change another way, then `nh os switch` by hand |
| `switch-review: the running system's flake-source is not a symlink`                                        | as above                                                                                      | as above                                                                                             |
| `The running system has no flake-source (built before switch-review existed), ...`                         | the running system is older than this review                                                  | not an error: review the change another way and switch; the next `update` compares                   |
| `No changes since the running system was built.`                                                           | nothing changed                                                                               | nothing to do                                                                                        |
| `usage: switch-review [--switch] [HOST] \| switch-review --dirs OLD NEW`                                   | an unknown option or more than one host                                                       | see Common tasks                                                                                     |

## Goal

An agent session (Claude Code, Codex, and everything they start: builds,
tests, `build.rs`, npm/MSBuild scripts, language servers) works on one
repository and sees only what that needs:

| Allowed                                                                      | Hidden                                                         |
| ---------------------------------------------------------------------------- | -------------------------------------------------------------- |
| the repository (read-write)                                                  | `~/Nextcloud`, `~/Documents`, `~/Pictures`, other repositories |
| `/nix/store`, the Nix daemon, its own caches                                 | `~/.ssh`, `~/.gnupg`, gpg-agent, YubiKey                       |
| the Claude and Codex login; their config read-only (`~/.claude`, `~/.codex`) | GNOME keyring / Secret Service, browser profiles               |
| network (model API, caches, registries)                                      | session D-Bus, `systemd --user`, Nextcloud client              |
| `/dev/kvm`: QEMU VMs incl. Windows (winvm)                                   | `/run/secrets`, Docker and libvirt system sockets              |

## Why today's setup is not a boundary

Outside a jail:

- Claude Code's deny rules match command text: another spelling of the same
  read passes ([claude-code.md](claude-code.md), "Permissions"). Its `sandbox`
  setting is unset.
- Codex's `read-only` sandbox forbids writes, not reads: it can read the whole
  disk, `~/Nextcloud` included.
- An agent running as `flodet` had ways to root that need no sandbox escape:
  the `docker` group (mount `/` into a container), the `libvirtd` group (a VM
  with the host disk attached), `wheel` with the published password
  `123456789` (`sudo` under any other spelling), and `trusted-users`, which
  was `@wheel` (the Nix manual calls a trusted user essentially root).
  Closed since design step 1: the `docker` group, and `trusted-users` is
  root-only on the workstations (servers: `server/hardening.nix`); since
  2026-11-27 also the `libvirtd` group. `sudo` with the simple password stays
  (your decision, 2026-11-27: no YubiKey for `sudo`), so an agent outside a
  jail can still become root. Only the jail (`no_new_privs`) closes that.
- `/run/user/1000` and the session bus reach gpg-agent (signing, SSH to the
  servers, sops with the YubiKey plugged in), the keyring
  (`org.freedesktop.secrets`), the Nextcloud client, gvfs mounts, and
  `systemd-run --user`, which starts a process outside any sandbox.
- Files the agent may write run later outside its session, as you: `.envrc`
  (direnv), `.nvim.lua` (after `:trust`), `.git/hooks/*` and `.git/config`
  (`core.hooksPath`, `core.fsmonitor`), `.claude/settings.json` hooks,
  `~/.claude/settings.json`, shell rc files.

## Options

|                                                                | Boundary                                                                                                         | VMs (`/dev/kvm`)                  | Effort, friction                                                       |
| -------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------- | --------------------------------- | ---------------------------------------------------------------------- |
| A. Claude Code's built-in sandbox (`sandbox.*`, bwrap + socat) | Bash and its children only; not the Read/Edit/Write tools, hooks, MCP or LSP servers, nor Codex run on its own   | `/dev/kvm` must be allowed        | settings only                                                          |
| B. **bubblewrap jail, same uid**                               | mount namespace: only bound paths exist; `no_new_privs` makes `sudo` and other setuid useless; own PID namespace | yes (`/dev/kvm` opens)            | one Nix-built wrapper; files keep your ownership                       |
| C. Separate Unix user per agent                                | kernel file permissions                                                                                          | yes (`/dev/kvm` is 0666)          | shared group/ACLs on every repo, `safe.directory`, two owners per file |
| D. MicroVM per project (microvm.nix)                           | own kernel                                                                                                       | nested KVM only, slow for Windows | store sharing via virtiofs, more RAM, per-VM networking                |

## Design: one jail per repository, you work inside it too

Decided 2026-11-27 ([ADR 0001](adr/0001-repository-jail.md)): option B, plus
host hardening, with option A as an optional inner layer. One repository per
jail. Your shell, Neovim, direnv and git for that repository run in the same
jail as the agents, so nothing written there is ever executed outside it.

1. **Close the root paths** (useful on its own, independent of agents).
   Implemented; `hosts/_shared/components/workstation.nix` asserts that only
   root is a trusted Nix user, that the `docker` group does not exist, and
   that `flodet` is in none of `docker`, `lxd`, `libvirtd`, `podman`:
   - `trusted-users = [ "root" ]` (the NixOS default) on the workstations
     only. Substituters are system-wide in `hosts/_shared/components/nix.nix`;
     a flake's `nixConfig` `extra-substituters` is no longer accepted for
     `flodet` there (add a cache to `nix.nix` instead). The servers keep
     `@wheel` (`server/hardening.nix`), because `nixos-rebuild --target-host`
     copies unsigned closures as the SSH user.
   - Rootless Docker instead of the `docker` group: `act` talks to
     `$XDG_RUNTIME_DIR/docker.sock`, `DOCKER_HOST` is set at login. The
     rootless daemon keeps its data in `~/.cache/docker` (`cacheSubvolume`,
     outside the `/home` snapshots). Images and volumes of the old system
     daemon sit unused in `/persist/var/lib/docker`; free them with
     `sudo rm -rf /persist/var/lib/docker` when you want (your call).
   - Agents never get the libvirt system socket: `flodet` is not in the
     `libvirtd` group (a system VM can attach the host disk). virt-manager
     uses `QEMU/KVM User session`, or asks for your password (polkit) for
     the system connection; winvm is plain QEMU and needs neither.
   - `sudo` stays for you; inside the jail `no_new_privs` disables it.
2. **`jail <repo>`** opens a shell in the jail of that repository
   (implemented: [jail.md](jail.md), VM test `checks.x86_64-linux.jail`;
   package `pkgs/jail`, `writeShellApplication` around `bwrap`). The first
   call starts a tmux server inside the jail, later calls attach to it, so
   every terminal of one repository shares one jail (processes, network,
   VMs). Start `claude`, `codex`, `nvim` from that shell.
   - `--unshare-all --die-with-parent --new-session`, `--tmpfs /home`, own
     `/proc`, `/dev`, `/tmp`.
   - Read-only: `/nix`, `/etc`, `/run/current-system`, and the Nix-made
     dotfiles the shell and editor need (`~/.zshrc`,
     `~/.config/{nvim,git,direnv}`, `~/.local/share/nvim/site`).
   - Read-write: the repository, the Nix daemon socket, `/dev/kvm`, a
     per-repository jail home (`~/.local/share/jails/<name>`: shell history,
     nvim state and `:trust` list, direnv allow list) and its own caches
     (`~/.cache/jails/<name>` as its `~/.cache`, outside the `/home`
     snapshots). Never the host's `~/.cache`: the Nix eval cache would feed
     the host's evaluations, and rootless Docker's data is in
     `~/.cache/docker`. (`<name>` is the repository's folder name plus a
     short hash of its path.)
   - Shared with the host: only the login (`~/.claude/.credentials.json`,
     `~/.codex/auth.json`). Every other host entry of `~/.claude` and
     `~/.codex` is read-only (config, instructions, plugins, hooks, scripts).
     Their state (transcripts, memory, plans, shell snapshots, plugin data)
     and `~/.claude.json` are per jail; `~/.claude.json` is seeded with the
     login and MCP servers on each start. Nothing written in a jail runs
     outside it or in another jail.
   - No `/run/user/1000`, no session bus, no gpg-agent, no SSH keys. Desktop
     notifications go through `xdg-dbus-proxy --talk=org.freedesktop.Notifications`
     only. Commits and tags made inside are unsigned (`commit.gpgSign` and
     `tag.gpgSign` false there); you do not commit inside, the host still
     signs.
   - Codex inside uses its jail profile (`danger-full-access`, approval
     `never`; `claude-code/codex/jail.config.toml`): the jail is the sandbox,
     so Codex's own would only add prompts for the network and for writes to
     the jail's caches.
   - **Push** stays outside and must not read the repository's config
     (`core.sshCommand`, `url.*.insteadOf`, hooks run code). `jail push <repo>`
     fetches into a mirror the jail cannot write
     (`~/.local/share/jails/<name>/mirror.git`) and pushes from there, to the
     URL `jail` recorded before jailed code first ran for the repository
     (or, without one, a URL you confirm on a terminal). `.git/config` and
     `HEAD` are read as data, never through a link. `git-upload-pack` honours
     no code-running repository config (`uploadpack.packObjectsHook` only
     from protected config, `git help config`), and runs in a sandbox with
     only `.git` bound anyway.
   - A GUI IDE (VS Code) on a jailed repository: only inside the jail with
     the Wayland socket bound (never the X11 socket, which lets any client
     read all input). Otherwise use nvim. (Not implemented: jail.md,
     "Limits", has no Wayland or X11 socket inside.)
3. **Network in its own namespace** with `pasta` (as rootless Podman does):
   outbound internet works, but the host's localhost services and abstract
   Unix sockets (Xwayland, some D-Bus) are not shared, which `--share-net`
   would do. winvm's port forwards on 127.0.0.1 then stay inside the jail.
   Done: `jail-run` puts each jail under `pasta` and next to an
   `xdg-dbus-proxy` for Notifications only. `pasta` forwards nothing but the
   ports a repository's approved `.jail` names (host `127.0.0.1` into the
   jail), maps no gateway, and sends DNS through its forwarder. The VM test
   asserts it ([jail.md](jail.md), "Network and D-Bus"). Later, if wanted:
   an egress allowlist (model APIs, Nix caches, registries) through a
   filtering proxy.
   Per repository, `.jail` adds forwarded ports and `ro`/`rw` folders.
   Jailed code can edit it, so only a copy you approved on a terminal (diff
   shown, typed `yes`) applies. Keys, logins and (as `rw`) what the host
   session runs are refused, and the repository and these paths are bound
   by fd after a check that no link was swapped in ([jail.md](jail.md),
   "Per-repository config (.jail)").
4. **Claude Code's sandbox inside the jail** for finer per-command rules, if
   wanted; the jail stays the boundary.
5. **Untrusted third-party code**: option D (microVM) for that repository.

Tested by hand on 2026-11-27 with a subset of these binds (`/nix`, `/etc`,
daemon socket, `/dev/kvm`, one repository, `--share-net`): `~/Nextcloud`
absent, `KVM_GET_API_VERSION` 12 on `/dev/kvm`, `nix build` through the
daemon and DNS worked; `/run/user/1000`, `systemd-run --user`, the Docker and
libvirt sockets unreachable. Also tested: read-only binds of `.git/hooks`
inside the writable repository do not hold (`mv .git .git.x && git init`).
That is why your own tools move into the jail, rather than the agent getting
read-only islands. Not tested yet: a real winvm boot, an interactive
`claude`/`codex` session inside the jail (`claude --version`, zsh, `graphify`
checked by hand).

The VM test `checks.x86_64-linux.jail` asserts the table above for step 2
(list in [jail.md](jail.md), "Tested").

## Review before switch

An agent may change anything in this repository, and root code sits
everywhere in it (every module, `hosts/<host>/`, `shell.nix`, `.envrc`,
`installer/`). Nothing it writes goes live until you switch, so the switch is
the human gate, and `update` shows you exactly what you are about to apply.
Code: `scripts/switch-review/switch-review.sh` (tests: `test.nix` next to it,
run by `checks.scripts`).

**What a system records.** `nixos-version --configuration-revision` names
the commit a host was built from (`self.rev`, else `self.dirtyRev`, else
`self.narHash`; an install from the stick names the stick's revision from
`.install-revision`; `mkHost` in `flake.nix`). So every commit, also a
docs-only one, is a new toplevel on every host, servers included.
Workstations also keep `/run/current-system/flake-source`, a link to the
flake source in the system closure (set in `mkHost`). Servers do not: their
closure would carry the whole repository, other hosts' encrypted secrets
included.

**Build what is reviewed.** `switch-review [HOST]` first copies the tree nix
would evaluate into the store:
`nix flake prefetch --json <flake>` (`.storePath`; the flake is
`NH_OS_FLAKE` or `NH_FLAKE`, set by `programs.nh.flake`; tracked files with
uncommitted changes, no untracked files). `nix flake metadata` would only
name the path of a dirty tree, not copy it. It builds exactly that store
path, `path:<store path>?rev=..&revCount=..&lastModified=..`
(`--no-update-lock-file`), so the evaluated tree is the reviewed one and a
later edit of the checkout cannot slip in. A clean tree keeps its revision
this way and gives the same toplevel as a `git+file` build. `path:` takes no
`dirtyRev`, so a dirty tree records its `narHash` instead (its revision
`<rev>-dirty` is in the review header). nix runs with `</dev/null`, so it can
never ask y/N for a `nixConfig` of the flake.

**Link checks.** After the build, the new `flake-source` must be a link whose
own target (one hop, `readlink` without `-f`) is exactly that store path;
otherwise it stops with "nothing was switched". A module that retargets the
link fails closed, also through a chain that ends at the right path (a
gitignored `~/.nix-config/.hop` the agent could later retarget), and the link
is never what the review reads. The running system's `flake-source`
(written by the last reviewed switch) must likewise be a link whose one-hop
target is an existing top-level `/nix/store/<hash>-source` directory. A
dangling link, a target outside the store or a chain stops; only no link at
all counts as a first switch.

**What the review prints.** It diffs the new store path against the running
one:

- Both revisions, and each side's `flake.lock` inputs (name, locked type,
  owner/repo and rev, url or path).
- The changed files (`A` added, `D` deleted, `M` modified, `T` type changed),
  and the full diff of every change except `docs/**/*.md` (names only;
  anything else under `docs/` is diffed). So Nix code must never import a
  `docs/**/*.md` file: its content is not shown. Every diff is shown in full,
  never capped (a small change in a big file is a small diff).
- A loud `!!` list for: symlinks (with their target), special files, type
  and mode changes (exec bit), files with NUL bytes, and inputs locked to
  `path`, `file`, a url without `https://` or `ssh://` (a bare path, `file:`)
  or another type than their `original`. Such an input is listed only if the
  old `flake.lock` does not lock it the same way (narHash and all): what the
  running system was built from is no news.
- After the diff, both lists again, the changed files with their diff line
  counts, so a long diff cannot scroll them away before nh asks.

Details of the comparison:

- Each tree is listed on its own with `find -printf '%P\0'`, which does not
  follow symlinks. A path a tree does not list itself counts as absent there
  and is never read. So a directory replaced by a link out of the tree
  (`hosts/p -> /proc`) shows as a type change and its old files as deleted.
- A file with NUL bytes is diffed as text with each run of NULs shown as one
  `^@`, and its first NUL's offset is listed: Nix reads a `.nix` file only up
  to there, while bash skips NULs.
- Files are compared as text (`diff -a`). Everything printed, nix's build
  output included (a `builtins.trace` of the new tree), passes `cat -v`, so
  CR, ESC and other control characters show as `^M`, `^[`, ... instead of
  acting on the terminal (non-ASCII shows as `M-...`). A newline in a name
  shows as `\n`.

**What it never does.** It runs no git on the repository: a jail may have
written `.git/config`, and a pager, external diff, textconv or fsmonitor
there could forge the output. It unsets `NIX_CONFIG`, calls nix as
`/run/current-system/sw/bin/nix` and nh by store path, and reads the new
revision from the prefetch. Nothing runs outside the nix sandbox before you
agree. Evaluation, import-from-derivation builds and fixed-output fetches of
the new tree do happen before the review.

**The switch.** `update` is the alias `switch-review --switch`
(`home/flodet/_shared/components/zsh.nix`). After the review it runs
`nh os switch --ask <the reviewed store path>`. nh (checked with 4.5.0)
accepts a store path as installable and leaves it as is (no evaluation),
builds it (a no-op, it exists), shows its package diff and asks
`Apply the config?` (default no). So the switch applies exactly the reviewed
build, and the prompt follows the review directly. This is smaller than
doing nh's diff, prompt, profile and `switch-to-configuration` by hand. If
the build or the review fails, `update` stops with "nothing was switched" and
never prompts; `nh os switch` by hand still works. nh runs with
`PATH=/run/wrappers/bin:/run/current-system/sw/bin`, not the dev shell's.

**Where it runs.** The alias calls the `switch-review` of your home profile
(reviewed at the last switch) by store path. The dev shell's `switch-review`
is the working tree's, unreviewed. Run `update` outside `~/.nix-config`:
inside it, direnv has already evaluated the repository's `shell.nix` and run
its `.envrc` when you entered the directory, before any review.

**Limits.** Only this machine: `/run/current-system` is local, so a
`--target-host` deploy to `moon` or `vps` is not reviewed. A system built
before this has no `flake-source`; the review says so, and the next switch
records it.

## VMs and Windows development

- winvm (`pkgs/winvm`, on PATH as `pkgs.winvm`) is plain QEMU/KVM without
  libvirt or root. Its code is in the Nix store, read-only in every jail
  already. Implemented ([jail.md](jail.md), "Windows VMs"; ADR 0007): every
  jail has its own `WINVM_HOME` in its cache, and the `.jail` line `winvm`
  binds the host's `state/images/` (the ~20 GB base images) and the SSH key
  they trust read-only into it. So every repository has its own VMs on
  shared base images, and `winvm commit` or `build` (changing a base image)
  happen outside, by you. User-mode networking (passt/slirp) is
  unprivileged; bridged or tap networking needs root: not in a jail.
- **Default: build on Linux, test in winvm.** .NET publishes `-r win-x64`;
  WinForms/WPF build with `EnableWindowsTargeting=true` and run only in the
  VM; Rust targets `x86_64-pc-windows-gnu` with a MinGW cross toolchain from
  the dev shell. The agent runs the result with
  `winvm run --dir build/ bin/app.exe` and reads exit code, output and the
  WinDbg analysis. This covers most .NET and Rust work, keeps the agent on
  Linux under the jail, and a reset VM is a second away.
- **Only when a toolchain exists only on Windows** (MSVC C++, Visual
  Studio-only project types, MSIX packaging and signing): the agent runs
  inside a winvm VM, which is then the sandbox. It gets the repository by git
  over SSH from the jail, never a share of the host home, has its own
  Claude/Codex login, and the VM is reset to a snapshot afterwards.

## Open

- Containers for jailed repositories (`act`, test databases) are done: the
  `containers` line of `.jail` ([jail.md](jail.md), "Containers"). The
  rootless Docker socket must not be bound into a jail: its containers can
  mount every file you own.
