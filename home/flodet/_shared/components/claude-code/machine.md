# This machine

- NixOS (nixos-unstable), configured declaratively by the flake in
  `~/.nix-config`: hosts, NixOS modules and home-manager (as a NixOS module).
  Its `AGENTS.md` and `docs/` describe it; read them before changing the
  system.
- Nothing imperative: no `nix-env -i`, `nix profile install`, global package
  managers, edits in `/etc` or unit files written by hand. A system or user
  change is a change to `~/.nix-config`, made there like any project; applying
  it (`update`, `nixos-rebuild switch`) is done by me.
- One-off tools: `nix run nixpkgs#<pkg>` or `nix shell nixpkgs#<pkg>`; project
  tools: the project's flake dev shell (direnv `use flake`).
- Impermanence: `/` is wiped on every boot. Only `/nix`, `/home`, `/boot` and
  the declared persist paths survive; state elsewhere is lost on reboot.
- Nix builds run in a sandbox without network: fetch with a fixed hash, or
  test against local fakes.
- Prebuilt Linux binaries need nix-ld; prefer the nixpkgs package or build
  from source in Nix.
- Desktop: GNOME on Wayland. Agents may run in a repository jail (`$JAIL`):
  only the repository and the paths its `.jail` grants are visible.
