{
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [ inputs.stylix.nixosModules.stylix ];

  stylix = {
    enable = true;
    # shortcut: stylix master still says 26.11 while nixos-unstable is 27.05 (2026-12-09),
    # so the check warns on every build; re-enable once stylix bumps its release.
    # Home Manager follows this (homeManagerIntegration.followSystem).
    enableReleaseChecks = false;
    # overrides the value stylix sets itself for this option
    targets.qt.platform = lib.mkForce "qtct";
    image = ../../../assets/planets-3440x1440.png;
    base16Scheme = "${pkgs.base16-schemes}/share/themes/dracula.yaml";
    polarity = "dark";
    fonts = {
      monospace = {
        name = "MonaspiceAr NFM";
        package = pkgs.nerd-fonts.monaspace;
      };
      sansSerif = {
        name = "MonaspiceAr NF";
        package = pkgs.nerd-fonts.monaspace;
      };
      serif = {
        name = "MonaspiceAr NF";
        package = pkgs.nerd-fonts.monaspace;
      };
      emoji = {
        package = pkgs.noto-fonts-color-emoji;
        name = "Noto Color Emoji";
      };
    };
  };
}
