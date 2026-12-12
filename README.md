# My Nix configurations

NixOS and home-manager configuration for my machines (`desktop`, `laptop`,
`moon`, `vps`), as one flake. AGENTS.md has the commands and the module map.

## Usage

```sh
nix develop      # the tooling (on a fresh install: nix-shell)
update           # this machine: build, review, switch (system and home-manager)
nix run .#check  # the quick check after a change (docs/testing.md)
```

## Structure

```
.
├── flake.nix      | Entry point: hosts, packages, dev shell, checks
├── .github/       | CI (build every host, flake checks, installer) and the weekly security workflow
├── secrets-stub/  | Fake secrets for CI and jails; the real ones are in a private repo (docs/secrets.md)
├── hosts/         | NixOS config per machine (+ _shared modules and components)
├── home/          | home-manager config per user and machine (+ _shared)
├── installer/     | Offline installer ISO (not a host)
├── scripts/       | Workflow scripts (dev shell / `nix run .#<name>`)
├── keys/          | Public keys only: admins, per-host sops keys, GPG/SSH
├── portable/      | opencode's and pi's config as plain files, generated (portable/README.md)
├── security/      | CVE scan whitelist
├── overlays/      | pkgs.inputs.*, patches
├── pkgs/          | Custom packages
├── assets/        | Wallpaper
└── docs/          | How-tos (see below)
```

## Docs

| Topic                                    |                                                      |
| ---------------------------------------- | ---------------------------------------------------- |
| Installing a machine (USB stick)         | [docs/installer.md](docs/installer.md)               |
| Secure Boot (laptop)                     | [docs/secure-boot.md](docs/secure-boot.md)           |
| Wiped root, what persists                | [docs/impermanence.md](docs/impermanence.md)         |
| Secrets (sops)                           | [docs/secrets.md](docs/secrets.md)                   |
| YubiKey                                  | [docs/yubikey.md](docs/yubikey.md)                   |
| Git and Git LFS                          | [docs/git.md](docs/git.md)                           |
| Cloud servers                            | [docs/cloud.md](docs/cloud.md)                       |
| Security updates, CVEs                   | [docs/security-updates.md](docs/security-updates.md) |
| Testing, VMs, closure diffs              | [docs/testing.md](docs/testing.md)                   |
| Neovim, per-project LSP                  | [docs/neovim.md](docs/neovim.md)                     |
| Claude Code                              | [docs/claude-code.md](docs/claude-code.md)           |
| Coding agents: what loads, what it costs | [docs/agents.md](docs/agents.md)                     |
| opencode (Qwen client)                   | [docs/opencode.md](docs/opencode.md)                 |
| pi (Qwen client)                         | [docs/pi.md](docs/pi.md)                             |
| Agent isolation (design, ADRs)           | [docs/agent-isolation.md](docs/agent-isolation.md)   |
| Repository jail (`jail`, `jail push`)    | [docs/jail.md](docs/jail.md)                         |
| Privacy, telemetry                       | [docs/privacy.md](docs/privacy.md)                   |

Decisions: [docs/adr/](docs/adr/). Open goals: [docs/goals.md](docs/goals.md).
