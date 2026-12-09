# After an install from the stick, ~/.nix-config is a plain copy of the repo
# without git history, locked to ~/.nix-secrets: a local repository that
# install-host made from the stick's secrets, so the machine evaluates and
# rebuilds without any network. On the first login with network this
# replaces ~/.nix-config with a checkout of GitHub's current main (HTTPS,
# public repo, no login needed) with scripts/nix-config-checkout (shared with
# the servers), which carries over only what the install added. Then
# nix-config-register locks the input `secrets` to ~/.nix-secrets again and,
# with the YubiKey plugged in, puts GitHub's secrets under this host's
# registration (PIN prompt); both repositories are committed locally and you
# push them (docs/secrets.md). nix-config-register is on PATH to finish that
# by hand.
{ pkgs, ... }:
let
  repo = "flodet-me/.nix-config";
  secretsRepo = "git@github.com:flodet-me/.nix-secrets.git"; # remote of ~/.nix-secrets
  inherit ((import ../../../../scripts { inherit pkgs; }))
    sops-sync
    nix-config-checkout
    nix-config-register
    ;
  # Runs in the ~/.nix-config checkout; nix from the system
  register = pkgs.writeShellScriptBin "nix-config-register" ''
    export PATH=${
      pkgs.lib.makeBinPath [
        pkgs.gnupg
        pkgs.libnotify
        sops-sync
      ]
    }:$PATH
    exec ${nix-config-register}/bin/nix-config-register "$HOME/.nix-secrets" ${secretsRepo}
  '';
in
{
  systemd.user.services.nix-config-checkout = {
    Unit = {
      Description = "Turn the installer's copy of ~/.nix-config into a git checkout";
      # The signed commit needs the session's display for the PIN prompt
      After = [ "graphical-session.target" ];
      ConditionPathExists = [
        "%h/.nix-config/flake.nix"
        "!%h/.nix-config/.git"
      ];
    };
    Service = {
      Type = "oneshot";
      # waits for the network by retrying
      Restart = "on-failure";
      RestartSec = 60;
      ExecStart = toString (
        pkgs.writeShellScript "nix-config-checkout" ''
          set -eu
          # nix from the system: nix-config-register locks the flake
          export PATH=${
            pkgs.lib.makeBinPath [
              pkgs.git
              pkgs.coreutils
            ]
          }:/run/current-system/sw/bin:$PATH
          # NIX_CONFIG_REPO_URL: only for testing against another repository
          exec ${nix-config-checkout}/bin/nix-config-checkout "$HOME/.nix-config" \
            "''${NIX_CONFIG_REPO_URL:-https://github.com/${repo}.git}" git@github.com:${repo}.git \
            ${register}/bin/nix-config-register
        ''
      );
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
  home.packages = [ register ];
}
