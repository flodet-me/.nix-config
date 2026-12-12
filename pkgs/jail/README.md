# jail

`jail` opens a git repository in a bubblewrap jail. Your shell, Neovim and
the agents (Claude Code, Codex, opencode) work inside it; code run there
cannot read the rest of your home, your keys or the host's services. Use it
for every repository an agent works on. `jail push` pushes the jail's
commits from outside.

Inside every jail this guide is
`/run/current-system/sw/share/doc/jail/README.md` (`jail --help` names it).
Design, the checks in detail, the tests and all limits: `docs/jail.md` in
the nix-config repository.

## What you need

- A workstation of this config (`jail` is installed system-wide there) with
  home-manager activated: the jail links your dotfiles from its generation.
- A terminal for the shared jail. A one-off command (`jail DIR -- CMD`)
  needs none.
- For the `.jail` line `containers` only: a range for you in `/etc/subuid`
  and `/etc/subgid` (NixOS: `users.users.<name>.autoSubUidGidRange`).

## Work in a jail

1. Open the repository's jail from any terminal:
   ```sh
   jail ~/Projects/foo     # or `jail` alone, anywhere inside the repository
   ```
   The first start prints where `jail push` will push, for example
   `jail: jail push /home/flodet/Projects/foo pushes to git@github.com:me/foo.git`.
   Then a shell opens inside the jail, in tmux. The bottom line shows
   `Ctrl-b then: d leave  c new window  n next  % split  ? keys`.
   `jail` in a second terminal attaches to the same session.
2. Work as usual: `claude`, `codex`, `opencode`, `nvim`, `git commit`. The
   repository's `.envrc` loads without `direnv allow`. Commits are unsigned
   (there is no gpg-agent inside). `$JAIL` holds the jail's name.
3. Leave with `Ctrl-b d`. The jail and its programs keep running;
   `jail ~/Projects/foo` comes back to them.
4. Push from a host terminal, outside the repository:
   ```sh
   jail push ~/Projects/foo
   ```
   You see git's usual push output.
5. When you are done, type `exit` in the last window, or run
   `jail stop ~/Projects/foo` (ends every shell in it). It prints
   `jail stop: stopped jail-foo-1a2b3c4d`.

A one-off command runs in a fresh jail of its own and passes on its exit
status. It needs no terminal:

```sh
jail ~/Projects/foo -- make test
```

Once a repository has a jail, work on it only inside. A host shell prompt,
editor or direnv in it runs code the jail wrote (`core.fsmonitor`, a flake's
shell hook). `jail push` is the one command meant for outside. On the host
`direnv allow` still applies: do not allow a jailed repository there.

`jail help` (or `jail --help`) lists every command by task. bash and zsh
complete commands, folders and jail names, and for `jail push` the
repositories with a jail, then the branches of its mirror.

### tmux keys

Press `Ctrl-b`, let go, then the key. Every attach shows a reminder.

| Keys                       | Does                                                                 |
| -------------------------- | -------------------------------------------------------------------- |
| `Ctrl-b d`                 | leave; the jail and its programs keep running, `jail DIR` comes back |
| `Ctrl-b c`                 | new window (a second shell)                                          |
| `Ctrl-b n` / `p` / `0`…`9` | next / previous / that window                                        |
| `Ctrl-b %` / `"`           | split side by side / one above the other                             |
| `Ctrl-b` arrow             | move to the pane in that direction                                   |
| `Ctrl-b z`                 | zoom the pane to full size and back (to select only its text)        |
| `Ctrl-b x`                 | close the pane (or type `exit`)                                      |
| `Ctrl-b [`                 | scroll back with arrows / PgUp, `q` ends                             |
| `Ctrl-b ?`                 | every key (`q` ends)                                                 |

The mouse works as in any terminal: drag to select, Ctrl+Shift+C or the
right-click menu to copy, the wheel scrolls back. With split panes or
several windows the scrollback mixes them; `Ctrl-b [` scrolls one pane's own
history. Your own settings go into `~/.tmux.conf` in the jail's home (read
after `pkgs/jail/tmux.conf`, at the jail's next start). The jail ends when
its last window closes.

## Ports and folders: .jail

No host port reaches the jail, and the jail sees no folder outside the
repository. A `.jail` file at the repository root asks for more (in a
container of worktrees: at the container's root):

```sh
# a dev server, opened in your browser as http://foo.localhost:5173
port 5173
# read-only, at the same path inside
ro ~/Datasets/images
# read-write
rw /srv/scratch/foo
# podman, docker and docker compose inside (Containers, below)
containers
# winvm with the host's Windows base images (Windows VMs, below)
winvm
```

Jailed code can write `.jail`, so `jail` applies only a copy you approved on
a host terminal, as `direnv allow` does:

1. Write `.jail`, inside or outside the jail, and check it:
   ```sh
   jail config ~/Projects/foo
   ```
   For the example above it prints, among other lines:
   ```
   would add: ports 5173 | ro /home/flodet/Datasets/images | rw /srv/scratch/foo | containers | winvm
   ```
   A bad line is named instead (exit status 1).
2. Restart the jail from a host terminal: `jail stop ~/Projects/foo` (ends
   every shell in it), then `jail ~/Projects/foo`. A one-off
   `jail DIR -- CMD` on a terminal asks the same.
3. `jail` shows the file (later: the diff against the copy you approved),
   then what it amounts to and a question:
   ```
   jail: in effect: ports 5173 | ro /home/flodet/Datasets/images | rw /srv/scratch/foo | containers | winvm
   Type yes to apply it (a running shared jail keeps its config until it restarts):
   ```
   Type `yes`. The jail starts with it.

Without a terminal, after any other answer, or with a bad line, the jail
starts anyway, with the copy you approved last (or nothing), and says that
`.jail` is not applied. Without a `.jail` nothing is applied. The approved
copy applies again, without asking, when the same `.jail` comes back.

### The lines

- `port N` (1024 to 65535): the host's `127.0.0.1:N` reaches the jail's
  `127.0.0.1:N`, only in that direction. The server inside listens on
  `127.0.0.1` or `0.0.0.0`, not on `::1` only. Open it in the browser as
  `http://<name>.localhost:N` (any name) so its cookies stay apart from your
  other local services.
- `ro PATH`, `rw PATH`: an existing directory or file, at the same path
  inside. Absolute or `~/...`, no symlink on the way, no `.` or `..`.
- `containers`: the jail's own rootless podman, `docker` and
  `docker compose` (Containers, below).
- `winvm`: the host's built Windows images and their SSH key, read-only,
  for VMs of the jail's own (Windows VMs, below).
- A line starting with `#` is a comment; blank lines are fine. Any other
  line is an error naming the line.
- Refused paths: `/tmp`; anything in `/nix`, `/etc`, `/run`, `/proc`,
  `/dev`, `/sys`, `/.snapshots`, `/persist`; your home and the folders above
  it (`/home`, `/`); the jails' state (`~/.local/share/jails`), `~/.cache`
  and the repository, each with what is in it and above it; in, at or above
  `~/.ssh`, `~/.gnupg`, `~/.claude`, `~/.codex`, `~/.claude.json`,
  `~/.local/share/keyrings`, `~/.password-store`; and as `rw` (fine as
  `ro`) the same for `~/.config`, `~/.local/state`, `~/.local/bin`,
  `~/.local/share/uv`.
- `rw` gives up the isolation for that path, and `ro` shows the jail
  whatever is in it: read the paths you approve.

### Check it: jail config

`jail config [--file FILE] [DIR]` works inside a jail and on the host. It
reads the repository's `.jail` (or `FILE`) as a start does and prints:

- `jail config:` and the path of the file it read (in a container of
  worktrees the container's);
- `would add: ports ... | ro ... | rw ...`, or an error naming the line
  (exit status 1);
- what is in effect: inside, in this jail (`in effect in this jail:`) and
  the file it came from (`applied from:`); on the host, the copy you
  approved (`approved:`, and `approved from: FILE` when it came from one);
- whether the file differs from that, and how to get it applied.

It never approves or writes anything. Inside a jail it cannot see the
host's paths, so it skips the checks that `ro`/`rw` paths exist, are a
directory or file, and have no symlink in them; the host makes them when you
approve. Inside, "in effect" comes from the environment the jail started
with (`JAIL_IN_EFFECT`, `JAIL_APPLIED_SHA256`, `JAIL_APPLIED_FROM`), which
code in the jail can change for itself.

### Another file: --file

`jail --file FILE [DIR] [-- CMD...]` reads `FILE` instead of the
repository's `.jail` for that start, with the same checks and the same
approval; the prompt names `FILE`. There is no include or merge: `FILE`
replaces `.jail`. `FILE` is a path on the host, relative to the current
directory. A link, a FIFO or more than 64 KiB is refused like a `.jail`; a
missing file or a directory is an error. The approved copy stays one per
jail, so a later start without `--file` asks about `.jail` again when its
text differs, and the other way round. A shared jail that already runs keeps
its config; attaching with a `FILE` that differs says so.

## jail push

```sh
jail push ~/Projects/foo                            # push the current branch
jail push ~/Projects/foo main --force-with-lease    # other git push arguments
```

Run it on the host, from outside the repository; inside a jail it refuses.
The first argument is `DIR` when it is a directory (one that looks like a
path, `/...`, `./...`, `../...`, must exist); otherwise `DIR` is the
current directory and every argument goes to `git push`. A folder here that
is also a branch is refused: say `jail push ./docs` (the folder) or
`jail push . docs` (the branch). `jail-push DIR [ARGS...]` is the same
command, with `DIR` required.

`jail push` pushes from a mirror the jail cannot see
(`~/.local/share/jails/<name>/mirror.git`) with your git and SSH key, and
never runs git in the repository. The URL is `origin`'s as recorded at the
first `jail` start. Without one, the first `jail push` shows the
repository's URL (jailed code may have written it) and asks for `yes`. Git
LFS objects of the pushed commits go along, checked against their oids
outside; a `.lfsconfig` in the repository is ignored.

## If something goes wrong

Messages start with `jail:` (`jail-push:` for `jail push`).

| You see                                                                                  | Probable cause                                                           | What to do                                                                                                       |
| ---------------------------------------------------------------------------------------- | ------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------- |
| `no home-manager generation at ... (home-manager not activated yet?)`                    | home-manager was never activated for you                                 | switch the system once (`update`), then start again                                                              |
| `not inside a git repository: DIR`                                                       | no `.git` in `DIR` or above it                                           | `git init` there, or name the repository                                                                         |
| `no terminal; use: jail DIR -- CMD...`                                                   | the shared jail started without a terminal (a script, a pipe)            | run it in a terminal, or use a one-off `jail DIR -- CMD`                                                         |
| `jail-foo-... is not running: journalctl --user -u jail-foo-...; jail stop ...`          | the jail's unit failed while starting                                    | read the journal it names, `jail stop DIR`, start again                                                          |
| `CMD is on the host only (this is jail NAME)`                                            | `list`, `status`, `stop`, `reset`, `push` or `rdp` inside a jail         | run it in a host terminal                                                                                        |
| `.../.jail is not applied (...); using the copy you approved last`                       | `.jail` changed and was not approved, or has a bad line (named above)    | fix the line if one is named; restart the jail on a host terminal and type `yes` (".jail", above)                |
| `.jail line N: ...: does not exist` (or another reason) and `no longer applies`          | a path of the approved copy is gone or now goes through a symlink        | restore the path, or change `.jail` and approve it on a terminal                                                 |
| `port N: 127.0.0.1:N is in use on the host; free it and start the jail again`            | a host program (or a winvm VM on the host) holds a port `.jail` names    | stop that program; a one-off jail starts without the port instead (`... not forwarded`)                          |
| `jail reset of NAME runs; start again after it`                                          | a `jail reset` of this jail is running                                   | wait for it, start again                                                                                         |
| `could not prepare .../home; to start over, reset its home (..., Reset)`                 | the jail home is broken (the line above names the step)                  | `jail reset DIR --home` (Reset, below)                                                                           |
| `DIR was jailed as a repository of its own, but its .git is gone`                        | an inner repository lost its `.git`; jailed code can move it             | restore that `.git`, or forget that jail with the `jail reset NAME --all` it names                               |
| `jail-push: no push URL stored for DIR; jailed code may have set this one`               | no URL was recorded at the first start (no remote then)                  | check the URL it shows; type `yes` if it is yours                                                                |
| `jail-push: refusing remote.origin.url ...: use ssh://, https://, user@host:path or ...` | the repository's URL is of a kind `jail push` does not use               | set an allowed `origin` URL in the repository, run `jail push` again (it asks)                                   |
| `jail-push: DIR has a detached HEAD: name the branch, e.g. jail push DIR main`           | no branch is checked out                                                 | name the branch                                                                                                  |
| `jail-push: refusing LFS object OID: ...`                                                | an LFS object in the jail is a link, has other content or the wrong size | find out what replaced the object in the jail's `.git/lfs/objects` (jailed code?), restore it inside, push again |
| `jail: no range for USER in /etc/subuid (...); containers need one`                      | no subuid range, and `.jail` has `containers`                            | set `users.users.<name>.autoSubUidGidRange` and switch                                                           |
| `jail: winvm: PATH: ...`                                                                 | the host's winvm images or key are not usable for `winvm` (named)        | fix the path it names (`docs/jail.md`, Windows VMs)                                                              |
| `jail rdp`: `port P (VM v) is not approved for jail NAME: add the line "port P" to ...`  | the VM's RDP port is not in the approved `.jail`                         | add the line it names, `jail stop NAME`, start the jail and approve                                              |
| `jail rdp`: `nothing listens on 127.0.0.1:P` or `... is not the forward of jail NAME`    | the jail or the VM is not running, or a host program holds the port      | start the jail and `winvm -n VM start` in it; free the port on the host, restart the jail                        |

## Containers

With the line `containers` in an approved `.jail`, the jail runs its own
rootless podman, with no daemon on the host and never the host's Docker or
Podman socket:

```sh
docker run --rm -p 8080:80 nginx:alpine   # or podman run ...
docker network create net && docker run -d --network net --name db postgres:alpine
docker compose up -d                      # real Compose v2; podman compose is the same
docker build -t app .
```

- Every jail instance (the shared jail, each one-off) starts its own podman
  API service; `DOCKER_HOST` points at its socket in the jail's
  `/run/user/<uid>`. It and every container end with the jail. One instance
  does not see another's containers; images, volumes and networks are
  shared through the jail's `~/.cache`.
- Images and containers run with many uids: your subuid range
  (`/etc/subuid`). Files a container writes into the repository can belong
  to uid 100000 and up. `jail reset` does not touch the repository: delete
  those with `podman unshare rm -rf PATH` inside the jail. In the jail's
  cache and state they go with `jail reset --all`.
- A port a container publishes (`-p 8080:80`) is on the jail's
  `127.0.0.1:8080`; add `port 8080` to `.jail` to reach it from the host.
- `--memory`, `--cpus` and other cgroup limits fail: no cgroup is delegated
  to podman. `docker build` uses podman's builder (no BuildKit).
- Cleanup: `podman system prune` / `podman volume prune` inside, or
  `jail reset --all` (stopped jail). `podman system prune --external` also
  deletes layers that another running instance of the jail uses.
- `podman volume ls` in a new instance lists no old volumes, but naming one
  again finds its data.

## Windows VMs

Every jail has a `WINVM_HOME` of its own, `~/.cache/winvm` inside (on the
host `~/.cache/jails/<name>/winvm`): `winvm` there never sees the host's
VMs. With the line `winvm` in an approved `.jail`, it also gets the host's
base images (`state/images`) and the key they trust (`state/id_ed25519`,
`.pub`), read-only, from where `winvm` on the host keeps them (`WINVM_HOME`,
else `~/.config/winvm/home`, else `~/.local/share/winvm`):

```sh
winvm images                     # the host's builds
winvm -n app start --headless --wait && winvm -n app ssh hostname
```

To see a VM's screen from the host:

1. Find its RDP port in the jail: `winvm list` (33890 + the VM's slot:
   33890 for `default`, 33891 for the first named VM).
2. Add `port 33891` (that port) to `.jail`, restart the jail and approve it.
3. On the host: `jail rdp ~/Projects/foo app` opens FreeRDP on it.

`jail rdp [DIR|NAME] [VM] [--clipboard] [-- FREERDP-ARGS...]` (host only)
starts FreeRDP (`xfreerdp`, as `winvm rdp` does) on `127.0.0.1:` 33890 + the
VM's slot, as winvm's user `dev`. Without VM it takes the jail's only VM,
else it lists them. It refuses a port that is not a `port` line of the
approved `.jail` (it says which line to add) or that is not that jail's
forward (a host VM there, the jail not running). One argument is DIR or
NAME: in the repository, `jail rdp . VM`.

- Only screen, keyboard and mouse: the VM is the jail's, so no host folder
  and no clipboard (FreeRDP 3 shares it by default; `jail rdp` turns it
  off). `--clipboard` shares it: the VM then reads what you copy on the
  host. What you add after `--` is yours (`/size:1600x900`, also
  `/drive:...`).
- Build and commit on the host: in a jail `winvm build` stops, and with the
  line `commit` and `destroy --all` stop and say the images are read-only.
  A host `build --force` or `commit` changes the base under the jail's VMs:
  reset them (`winvm -n NAME reset`) or make them again.
- A VM's disk refers to its base by the jail-side path: it runs in that
  jail only.
- Its SSH and RDP ports are on the jail's `127.0.0.1`, fixed when the VM is
  made. A host VM in the same slot holds that port, and the shared jail
  then does not start: set `RDP_PORT` in the jail's
  `~/.cache/winvm/config.local.env` (and the port line) to another base,
  and run FreeRDP by hand (`jail rdp` takes winvm's base 33890). The host's
  `config.local.env` is not in the jail.
- No sound (no PipeWire in the jail) and no `winvm rdp`/`view` window
  inside (no display).
- The VMs go with `jail reset --all`; `--home` keeps them.
- Start, stop and destroy a VM in the jail instance that started it (the
  shared jail or that one-off): another instance does not see its QEMU.
- The host's `WINVM_HOME` must not be in a repository you jail: the start
  refuses it.
- The jail can read everything in the images folder, including the answer
  file with the Windows password and the swtpm CA key, and the private key:
  whoever runs in the jail can log in to any VM built from these images
  that it can reach. The host's VMs listen on the host's `127.0.0.1`, which
  a jail does not reach.

## What the jail sees

- **read-write:** the repository; its own `~/.cache`; the Claude Code and
  Codex logins; the Nix daemon; `/dev/kvm`; the `rw` paths of an approved
  `.jail`.
- **read-only:** `/nix`, `/etc`, the system; your `~/.claude`, `~/.codex`
  and `~/.config/opencode` config; the `ro` paths of an approved `.jail`.
- **its own:** a home (`~/.local/share/jails/<name>/home`) with your
  home-manager dotfiles linked in, its own Claude Code, Codex and opencode
  state, `/tmp`, a network namespace.
- **hidden:** the rest of `/home` (other repositories, documents, SSH and
  GPG keys), gpg-agent and SSH agent, the session bus except notifications,
  services on the host's `127.0.0.1`, `/run/secrets`, `sudo`.

Outbound network works. No host port reaches the jail unless `.jail`
forwards it. Inside, codex runs with its jail profile (no sandbox or prompts
of its own: the jail is the boundary); opencode runs without its background
service (each command its own server) and reaches its model server only as
outbound traffic, not on the host's `127.0.0.1`.

A jail covers the nearest directory above `DIR` with a `.git` directory, so
worktrees and submodules use their repository's jail. A container of
worktrees around a bare repository (`.git` a file `gitdir: ./.bare`) has one
jail for all of them. The shared jail is the user unit `jail-<name>`
(`<name>`: the folder name plus a hash of its path; inside, `$JAIL`) running
a tmux server.

`config`, `list`, `status`, `stop`, `reset`, `push`, `rdp` and `help` are
always commands, so that they mean the same in every folder: open a
directory named `list` as `jail ./list`.

## Manage jails

```sh
jail list                     # every jail, one line each
jail status [DIR]             # one jail in detail
jail stop [DIR|NAME]          # stop its shared jail (ends every shell in it)
jail stop --all               # stop every shared jail
```

- `jail list` shows each jail's name, its repository (`?` for a jail last
  started before jail recorded it, `(gone)` when that folder no longer
  exists), whether its shared jail runs and how many one-off jails, its
  `.jail` (`approved`, `pending` your approval, `refused`, `none`, or `?`
  when it cannot be read; followed by `(FILE)` when the approved copy came
  from `--file FILE`), the push URL and the size of its home and cache.
- `jail status [DIR]` prints what `jail config` does, then whether it runs,
  its unit, the tmux clients attached, its state and cache folders and the
  push URL.
- `NAME` is a name from `jail list`; an argument is taken as `NAME` when
  `~/.local/share/jails/NAME` exists and no directory of that name is in the
  current one, otherwise as `DIR`. A jail whose repository is gone is
  reached by its `NAME`.
- `jail stop` stops shared jails only; it says how many one-off jails still
  run (end those where they run).
- These commands run on the host only.

## Reset

```sh
jail reset [DIR|NAME] --approved   # the approved .jail (and where it came from): the next start asks again
jail reset [DIR|NAME] --home       # the jail home (history, nvim state, trust lists, Claude/Codex state) and its Claude plugin data
jail reset [DIR|NAME] --all        # all its state (also the push mirror and its stored URL) and its caches (~/.cache inside)
```

`jail reset` refuses while the jail runs (shared or one-off) or a start of
it is still asking or preparing. It lists exactly what it deletes and asks
`Delete them? [y/N]` on the terminal, then checks again; without a terminal
it deletes nothing. After `--all` the next `jail` start records the push URL
again from the repository, which jailed code may have changed: check the URL
it prints. It also asks about `.jail` again. The cache of a jail from before
`~/.cache/jails`, unused, is `~/.local/share/jails/<name>/home/.cache`
(`--home` deletes it).

## Limits

- No GUI programs or GPU compute inside (no Wayland, X11 or `/sys`; with
  `containers`, only the jail's own cgroup).
- Writes to your `~/.claude`, `~/.codex` and `~/.config/opencode` config
  fail inside (settings toggles, plugin installs, codex's trusted folders,
  `opencode service start`): change them outside.
- A running jail keeps its `.jail` config, its home-manager files and its
  copy of host files that the host replaces (a login refreshed outside, a
  switch) until it restarts.
- Outbound traffic leaves as yours: the LAN and host services listening on
  other addresses than loopback are reachable. There is no egress
  allowlist.
- A forwarded port is open to every local user and process; a page served
  from the jail runs in your normal browser.
- A tmux server inside can draw anything in your terminal, also a prompt
  that looks like the host's.
- The rest: `docs/jail.md`, Limits.
