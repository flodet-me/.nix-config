# After an install from the stick, ~/.nix-config is a plain copy of the repo
# without git history. On the first login with network this replaces it with
# a checkout of GitHub's current main (HTTPS, public repo, no login needed)
# with scripts/nix-config-checkout (shared with the servers), which carries
# over only what the install added. Then, with the YubiKey plugged in, the
# private secrets repository is cloned to ~/.nix-secrets (SSH), its .sops.yaml
# regenerated, the secrets re-encrypted (PIN prompt) and both repositories
# committed locally: you push them and lock the new secrets (docs/secrets.md).
{ pkgs, ... }:
let
  repo = "flodet-me/.nix-config";
  secretsRepo = "git@github.com:flodet-me/nix-secrets.git"; # flake input `secrets`
  inherit ((import ../../../../scripts { inherit pkgs; })) sops-sync nix-config-checkout;
  # Runs in the new checkout, only right after nix-config-checkout made it
  register = pkgs.writeShellScript "nix-config-register" ''
    set -eu
    notify() { notify-send --app-name=nix-config "$1" "$2" || true; echo "$1: $2"; }
    host=$(uname -n)
    if [ -z "$(git status --porcelain)" ]; then
      notify "~/.nix-config is ready" "Checkout of GitHub's main, nothing to commit."
      exit 0
    fi
    publish="push ~/.nix-secrets; in ~/.nix-config: nix flake update secrets, commit, push (docs/secrets.md)"
    todo="Plug in the YubiKey, then: git clone ${secretsRepo} ~/.nix-secrets (if missing); cd ~/.nix-config && sops-sync; commit both repositories; $publish"
    if [ ! -d "$HOME/.nix-secrets" ] && ! { gpg --card-status >/dev/null 2>&1 && git clone --quiet ${secretsRepo} "$HOME/.nix-secrets"; }; then
      notify "~/.nix-config needs the YubiKey (or cloning the secrets failed)" "$todo"
      exit 0
    fi
    if ! sops-sync --no-reencrypt; then
      notify "~/.nix-config: sops-sync failed" "See: journalctl --user -u nix-config-checkout"
      exit 0
    fi
    msg="$host: register sops host key"
    if gpg --card-status >/dev/null 2>&1 && sops-sync &&
      git -C "$HOME/.nix-secrets" add -A && git -C "$HOME/.nix-secrets" commit --quiet -m "$msg" &&
      git add -A && git commit --quiet -m "$msg"; then
      notify "~/.nix-config is ready" "Registration of $host committed in both repositories. Then: $publish"
    else
      notify "~/.nix-config needs the YubiKey (or a commit failed)" "$todo"
    fi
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
          # nix from the system: sops-sync evaluates the flake
          export PATH=${
            pkgs.lib.makeBinPath [
              pkgs.git
              pkgs.coreutils
              pkgs.gnupg
              pkgs.libnotify
              sops-sync
            ]
          }:/run/current-system/sw/bin:$PATH
          # NIX_CONFIG_REPO_URL: only for testing against another repository
          exec ${nix-config-checkout}/bin/nix-config-checkout "$HOME/.nix-config" \
            "''${NIX_CONFIG_REPO_URL:-https://github.com/${repo}.git}" git@github.com:${repo}.git \
            ${register}
        ''
      );
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
