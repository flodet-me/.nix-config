_: {
  imports = [
    ../_shared/global.nix
    ../_shared/desktop.nix
  ];

  # First-install release, never raised afterwards (docs/impermanence.md).
  home.stateVersion = "26.11";
}
