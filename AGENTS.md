# Repository Guide (AGENTS.md)

Personal Nix flake managing NixOS system configs and home-manager user configs across `desktop`, `laptop`, `moon`, and `vps`.

## Commands

```sh
# Enter dev shell (provides sops, fmt and its formatters, deadnix, statix, shellcheck, actionlint, nixd, nom, act, claude-code, ...)
nix develop            # on a configured system with flakes enabled
nix-shell              # on a blank NixOS install (bootstraps the same tooling)
# direnv (.envrc: `use flake`) enters the shell automatically on cd.

# Build & validate (never run `nixos-rebuild switch` on the current host when testing)
nix fmt             # treefmt (treefmt.toml): every text file; a second run changes nothing
nix run .#check     # Check (minutes): formatting, scripts, sops-encrypted, portable, install-host, every host evaluated, `nix flake check --no-build`; `-- --jail` adds the jail VM test; in a jail (or `-- --stub-secrets`) it uses ./secrets-stub
nix run .#gate      # Gate: `nix flake check` (every check, jail VM test included), install-host, every host's toplevel
nix run .#portable  # rewrite portable/ (opencode's and pi's config as plain files for any machine, portable/README.md) after changing their sources; checks.portable fails while it differs

# Apply / deploy (human-run)
update                                                       # current machine: build, review (switch-review), then `nh os switch --ask` of that build; run outside the repo
nixos-rebuild switch --flake .#<HOST> --target-host <HOST> --sudo --use-substitutes   # target fetches from caches, not the workstation's upload

# Workflow scripts (dev shell, sources in scripts/)
make-installer-stick                       # build offline installer ISO, write+verify USB stick
installer-vm [--boot]                      # try the installer in QEMU
sops-register-host <host> <age-pubkey>     # add/replace a host key (keys/hosts/), then sops-sync
sops-sync                                  # regenerate ~/.nix-secrets/.sops.yaml + re-encrypt there (YubiKey)
provision-server <host> root@<ip>          # first install of a cloud server
check-cves [host...]                       # known CVEs in what the hosts run (docs/security-updates.md)
switch-review [HOST]                       # prefetch the tree, build exactly it, diff it against the running system, no git (docs/agent-isolation.md)
claude-plugins-sync                        # install declared Claude Code plugins now (docs/claude-code.md)
agents-context [--session FILE]            # what enters the agents' context per plugin, session and spawn (docs/agents.md)

# On the workstations' PATH (home-manager)
opencode                                   # second coding agent on Qwen4-35B-A3B from an OpenAI-compatible server (client only, untested; docs/opencode.md)
pi                                         # third coding agent, the same Qwen server, no permission system (client only, untested; docs/pi.md)
winvm help                                 # Windows test VMs on QEMU/KVM (pkgs/winvm/README.md); data in WINVM_HOME
nix-config-register --interactive          # in ~/.nix-config after an install: the first-login setup window by hand: register the host on GitHub's secrets (YubiKey), commit, offer to push (docs/installer.md)
ux-drive --help                            # a TUI or CLI in tmux, a desktop app in a headless cage, for the ux-reviewer agent (pkgs/ux-drive)
```

## Architecture

- **`flake.nix`**: Entry point defining `nixosConfigurations` (`desktop`, `laptop`, `moon`, `vps`) via `mkHost`, `installer-iso` / `install-host` (in `installer/`, not a host), `overlays`, `packages`, `apps` (`check`, `gate`), `devShells`, `formatter`, and `checks`. `inputs` and `outputs` (`self`) are passed via `specialArgs` / `extraSpecialArgs`; hosts also get `fromSecrets "<path>"`, one file of the private input `secrets`.
- **Host facts (`hosts/_shared/components/host-role.nix`)**: `host.role` (`workstation` or `server`) and `host.user` (`flodet`). Read `config.host.user` instead of hardcoding the username.
- **`home-manager` wiring**: Only `desktop` and `laptop` (`user = true`) include home-manager as a NixOS module; a single `nixos-rebuild switch` applies both system and user configs. `moon` and `vps` are server-only (`hosts/_shared/components/server`).
- **Parallel `_shared` + per-host layering**:
  - `hosts/`: Every host imports `_shared/global.nix`. Workstations import `_shared/components/workstation.nix`; servers import `_shared/components/server`. Hosts add hardware (`nixos-hardware`, `hardware-configuration.nix`), disk layout (`impermanence/disko.nix`), hostname, and extras (`nvidia-*`, `gaming.nix`, `data-disk.nix`, ...).
  - `home/flodet/`: `<host>/default.nix` imports `_shared/global.nix` (CLI tools) and `_shared/desktop.nix` (GUI apps, GNOME, stylix, Claude Code, YubiKey) and adds host-specific packages.
- **Adding functionality**: Create a self-contained module under the relevant `_shared/components/` directory and import it from `workstation.nix`, a single host, or `server/`. Nothing is global unless imported by `global.nix`.
- **Git**: your config is home-manager's (`home/flodet/_shared/components/git`); workstations also have a system one (`hosts/_shared/components/git.nix`: `/etc/gitconfig` with the Git LFS filter, for root, services and jails; a unit that works on an LFS repository needs git-lfs on its `path`: the filter and LFS's hooks call it by name); servers have no system git config. LFS here, in Nix flakes (`inputs.self.lfs`, `?lfs=1`) and for treefmt excludes: [docs/git.md](docs/git.md).
- **`portable/`**: opencode's and pi's global config as plain files to copy onto a machine without Nix; generated from `home/flodet/_shared/components/{opencode,pi}/config.nix` (`components/portable.nix`), never edited by hand.
- **Overlays (`overlays/default.nix`)**: Exposes `pkgs.inputs.<flake>`, `additions` (`pkgs/`), and `modifications`.

## Impermanence & Storage

- All four hosts use btrfs (`impermanence/disko.nix`; LUKS on `desktop` and `laptop`, plain on `moon` and `vps`) and wipe `/` to an empty subvolume on every boot. Only `/nix`, `/home`, `/boot`, and paths declared in `hosts/_shared/components/impermanence/default.nix` (`/persist`; all of `/var/lib` on servers) survive.
- When enabling a NixOS service on a workstation that stores state in `/var/lib` or `/etc`, add it to the persist list. Shared names live in `impermanence/names.nix`. See `docs/impermanence.md`.
- `~/.cache` uses its own `cacheSubvolume` outside `/home` snapshots; `desktop` bind-mounts `~/Projects` and `~/Games` from its encrypted second disk (`components/data-disk.nix`, erased on install—keep projects in git).
- The laptop boots Limine with Secure Boot (`components/secure-boot.nix`, keys in the persisted `/var/lib/sbctl`, enrolled by hand); the others systemd-boot (`components/uefi-boot.nix`). See `docs/secure-boot.md`, ADR 0016.
- Workstation upkeep lives in `components/workstation-health.nix`; libvirt secret-key repair in `components/libvirt.nix`.

## Secrets (sops-nix)

- The encrypted `*secrets.yaml` and `.sops.yaml` live in a private repository (`flodet-me/.nix-secrets`); the flake input `secrets` is its local checkout `git+file:///home/flodet/.nix-secrets`, so evaluating needs no network (offline installs, isolated machines). Never add a secrets file here. CI and jails build against `secrets-stub/` (same key names, fake values: a new key goes there too). A secrets change: commit there, `nix flake update secrets` here (locks the local HEAD), push both; `flake.lock` must lock it as git, never as `path:` (the Check fails). See `docs/secrets.md`, ADR 0015.
- Secrets are system-level only, decrypted to `/run/secrets/<name>`. Declare them with `sopsFile = fromSecrets "<path>"`; never reference secret values in Nix, only `config.sops.secrets.<name>.path` (or `osConfig.sops.secrets.<name>.path` in home-manager).
- `.sops.yaml` is generated by `sops-sync` from `keys/admins`, `keys/hosts/*.age`, and `host.role`—never edit it by hand. `checks.<system>.sops-encrypted` fails on plaintext in a secrets file and on a secrets file outside `secrets-stub/` here.
- Login password on workstations is intentionally `123456789` (`docs/secrets.md`, `hosts/_shared/users/flodet/default.nix`).

## Testing & Verification

See [docs/testing.md](docs/testing.md) for quick checks, closure diffs (`nix store diff-closures` / `diff -rq`), `act`, `vmWithDisko`, end-to-end installer ISO testing, timings, and mandatory VM/ISO cleanup rules.

## Conventions

- Formatting: `nix fmt` (treefmt, `treefmt.toml`) formats every tracked text file, the flake check `formatting` fails on any change it would make, and a file type without a formatter fails both: give it one there (or an exclude with the reason). Nix is RFC-style `nixfmt`; Markdown, JSON and YAML `prettier` (Claude Code's settings JSON as `JSON.stringify` writes it); TOML `taplo`; shell `shfmt` + `shellcheck`; Lua `stylua`; Python `ruff`; the rest whitespace only. Only `treefmt.toml` counts: the formatters' flags make them ignore config files above the tree and in HOME (the check tests it). A repo-wide reformat goes into `.git-blame-ignore-revs` (once per clone: `git config blame.ignoreRevsFile .git-blame-ignore-revs`). New files must be tracked or added with `git add -N <file>` so flakes see them.
- `stateVersion` is the release of a machine's first install and is never raised afterwards (`desktop`, `laptop`, `moon` are `26.11`; `vps` template is `26.05`).
- When an unstable package is broken, add a pinned input for it then (`nixpkgs-stable` was removed 2026-11-27 because nothing used it). Why: [ADR 0004](docs/adr/0004-nixos-unstable.md).
- NixOS unit scripts (`script`, `preStart`, ...) are shellchecked at build time and run with `nounset`/`pipefail` (`systemd.enableStrictShellChecks` in `hosts/_shared/global.nix`); CI builds every flake check, the VM tests (jail, ux-drive-desktop, impermanence-rollback) only where KVM exists (docs/testing.md).
- GitHub Actions are pinned to commit SHAs (updated by Dependabot); keep `.github/act` compatibility via `if: ${{ !env.ACT }}`.
- Scripts and services must report which step failed and leave a retryable state (`install-host`, `provision-server`, `claude-plugins-sync`, `nix-config-checkout`, `nix-config-register`).
