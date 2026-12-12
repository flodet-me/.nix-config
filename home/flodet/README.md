# flodet

[home-manager](https://github.com/nix-community/home-manager) configuration
for [`flodet`](https://github.com/flodet-me). It runs as a NixOS module, so
one `nixos-rebuild switch` (or `update`) applies it with the system. Only
`desktop` and `laptop` have it.

```
.
├── _shared     | Modules shared by or optional for the machines
└── <host>      | Per-machine entry point (imported by flake.nix)
```

- Public GPG key: [keys/flodet.asc](../../keys/flodet.asc) (docs/yubikey.md).
- Secrets are system-level (`hosts/_shared/users/flodet`), read here via
  `osConfig.sops.secrets.<name>.path`. See
  [docs/secrets.md](../../docs/secrets.md).
