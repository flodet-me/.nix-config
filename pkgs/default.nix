# Custom packages. Exposed as flake packages and as pkgs.* through
# overlays/default.nix `additions`; called with `{ pkgs }`.
{ pkgs }:
{
  easydotnet = pkgs.callPackage ./easydotnet { }; # easy-dotnet.nvim's server (docs/neovim.md)
  jail = pkgs.callPackage ./jail { }; # docs/jail.md
  winvm = pkgs.callPackage ./winvm { }; # pkgs/winvm/README.md
}
