# After an install from the stick, ~/.nix-config is a plain copy of the repo
# without git history, locked to ~/.nix-secrets: a local repository that
# install-host made from the stick's secrets, so the machine evaluates and
# rebuilds without any network. On the first login with network this
# replaces ~/.nix-config with a checkout of GitHub's current main (HTTPS,
# public repo, no login needed) with scripts/nix-config-checkout (shared with
# the servers), which carries over only what the install added. Then
# `nix-config-register --lock-only` locks the input `secrets` to
# ~/.nix-secrets again and commits ~/.nix-config.
# Registering needs you (YubiKey PIN), so it runs in a window: while
# install-host's marker (~/.local/state/nix-config/setup-pending) is there,
# every login opens a terminal with `nix-config-register --interactive`, which
# explains and asks before each step, offers to push and removes the marker.
# Closed before it was done, it leaves a notification with a button that
# opens it again (nix-config-setup-reminder). docs/installer.md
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
    exec ${nix-config-register}/bin/nix-config-register "$@" "$HOME/.nix-secrets" ${secretsRepo}
  '';
  pending = ".local/state/nix-config/setup-pending"; # in HOME, as register.sh has it
  # The setup window, while the marker says it is still to do
  setup = pkgs.writeShellScript "nix-config-setup" ''
    [[ -e "$HOME/${pending}" ]] || exit 0
    exec ${pkgs.gnome-console}/bin/kgx --title "Set up this machine" \
      --working-directory "$HOME/.nix-config" -- ${register}/bin/nix-config-register --interactive
  '';
in
{
  systemd.user.services.nix-config-checkout = {
    Unit = {
      Description = "Turn the installer's copy of ~/.nix-config into a git checkout";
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
            ${register}/bin/nix-config-register --lock-only
        ''
      );
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # Started by a setup window that closed before it was done
  systemd.user.services.nix-config-setup-reminder = {
    Unit = {
      Description = "Remind to finish setting up this machine";
      ConditionPathExists = "%h/${pending}";
    };
    Service.ExecStart = toString (
      pkgs.writeShellScript "nix-config-setup-reminder" ''
        # waits for the click: the button works only while this runs
        action=$(${pkgs.libnotify}/bin/notify-send --app-name=nix-config --action=open="Set up now" \
          "This machine is not set up yet" "Registering it in the secrets needs the network and the YubiKey.") || exit 0
        # not exec: a window closed early starts this unit again, which works
        # only once it has ended
        [[ $action != open ]] || exec ${pkgs.systemd}/bin/systemd-run --user --collect --quiet ${setup}
      ''
    );
  };

  xdg.configFile."autostart/nix-config-setup.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Set up this machine
    Exec=${setup}
    NoDisplay=true
  '';
  home.packages = [ register ];
}
