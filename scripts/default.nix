{
  pkgs ? import <nixpkgs> { },
  ...
}:
let
  # Names shared with the NixOS config (sops key path, ...)
  names = import ../hosts/_shared/components/impermanence/names.nix;

  # A script from ./<name>/<name>.sh; `subst` replaces @placeholders@.
  script =
    name: runtimeInputs: subst:
    pkgs.writeShellApplication {
      inherit name runtimeInputs;
      text = builtins.replaceStrings (builtins.attrNames subst) (builtins.attrValues subst) (
        builtins.readFile ./${name}/${name}.sh
      );
    };
in
rec {
  # Workflow scripts (in the dev shell and `nix run .#<name>`), see
  # docs/installer.md, docs/secrets.md, docs/cloud.md
  # nix itself comes from the system (same version as the store)
  # Tested while built (its source, with a stub sops; the real sops with age keys).
  sops-sync =
    let
      tools = with pkgs; [
        git
        jq
        gawk
        findutils
        gnugrep
        coreutils
      ];
    in
    pkgs.writeShellApplication {
      name = "sops-sync";
      runtimeInputs = tools ++ [
        pkgs.sops
        pkgs.gnupg
      ];
      text = builtins.readFile ./sops-sync/sops-sync.sh;
      derivationArgs = {
        nativeBuildInputs = tools ++ [
          pkgs.shellcheck
          pkgs.util-linux # script(1): a terminal for the test
          pkgs.age # age-test.sh: real keys for the real sops
          pkgs.sops
        ];
        postCheck = ''
          shellcheck ${./sops-sync/test.sh}
          bash ${./sops-sync/test.sh} ${./sops-sync/sops-sync.sh}
          shellcheck ${./sops-sync/age-test.sh}
          bash ${./sops-sync/age-test.sh}
        '';
      };
    };

  # Writes opencode's and pi's config for any system (packages.portable-tree)
  # into portable/ (portable/README.md, checks.portable)
  portable = script "portable" [ pkgs.coreutils ] {
    "@tree@" = "${pkgs.callPackage ../home/flodet/_shared/components/portable.nix { }}";
  };

  sops-register-host = script "sops-register-host" [
    pkgs.git
    sops-sync
  ] { };

  make-installer-stick = script "make-installer-stick" (with pkgs; [
    util-linux
    udisks
    gawk
    diffutils
    git
    coreutils
    gnugrep
  ]) { };

  provision-server = script "provision-server" (with pkgs; [
    nixos-anywhere
    age
    openssh
    git
    coreutils
    findutils
    sops-register-host
  ]) { "@sopsKey@" = names.sopsAgeKey; };

  # Tested while built (its source, with a stub vulnix).
  check-cves = pkgs.writeShellApplication {
    name = "check-cves";
    runtimeInputs = with pkgs; [
      vulnix
      jq
      git
      coreutils
    ];
    text = builtins.readFile ./check-cves/check-cves.sh;
    derivationArgs = {
      nativeBuildInputs = [
        pkgs.shellcheck
        pkgs.jq
      ];
      postCheck = ''
        shellcheck ${./check-cves/test.sh}
        bash ${./check-cves/test.sh} ${./check-cves/check-cves.sh}
      '';
    };
  };

  # Turns install-host's plain copy into a git checkout (docs/installer.md);
  # its test runs while building it.
  nix-config-checkout = pkgs.writeShellApplication {
    name = "nix-config-checkout";
    runtimeInputs = [
      pkgs.git
      pkgs.coreutils
    ];
    text = builtins.readFile ./nix-config-checkout/nix-config-checkout.sh;
    derivationArgs = {
      nativeBuildInputs = [
        pkgs.git
        pkgs.shellcheck
      ];
      postCheck = ''
        shellcheck ${./nix-config-checkout/test.sh}
        bash ${./nix-config-checkout/test.sh} "$target"
      '';
    };
  };

  # Registers a newly installed host in the secrets, offline first
  # (register.sh); the user service runs it after nix-config-checkout.
  # Its test runs while building it.
  nix-config-register = pkgs.writeShellApplication {
    name = "nix-config-register";
    runtimeInputs = [
      pkgs.git
      pkgs.coreutils
      pkgs.util-linux # flock
    ];
    text = builtins.readFile ./nix-config-checkout/register.sh;
    derivationArgs = {
      nativeBuildInputs = [
        pkgs.git
        pkgs.shellcheck
        pkgs.util-linux # flock, also in the test
      ];
      postCheck = ''
        shellcheck ${./nix-config-checkout/register-test.sh}
        bash ${./nix-config-checkout/register-test.sh} "$target"
      '';
    };
  };

  # The Check and the Gate (CLAUDE.md `## Factory`, docs/testing.md):
  # `nix run .#check` / `.#gate` from the repository root. Tested while built.
  check = pkgs.writeShellApplication {
    name = "check";
    meta.description = "Fast check: formatting, scripts, secrets, install-host, evaluation";
    text = builtins.readFile ./check/check.sh;
    derivationArgs = {
      nativeBuildInputs = [ pkgs.shellcheck ];
      postCheck = ''
        shellcheck ${./check/test.sh}
        bash ${./check/test.sh} "$target"
      '';
    };
  };
  gate = pkgs.writeShellApplication {
    name = "gate";
    meta.description = "Full gate: nix flake check, install-host and every host";
    runtimeInputs = [ check ];
    text = ''exec check --gate "$@"'';
  };

  # `nix fmt` (treefmt.toml; also `fmt` in the dev shell). `formatters` is
  # what treefmt calls: the dev shell has them too, so Neovim formats a saved
  # file as `nix fmt` does (docs/neovim.md).
  fmt-pipe = pkgs.writeShellApplication {
    name = "fmt-pipe";
    # sed: the filter treefmt.toml gives it
    runtimeInputs = [
      pkgs.diffutils
      pkgs.coreutils
      pkgs.gnused
    ];
    text = builtins.readFile ./fmt-pipe/fmt-pipe.sh;
    derivationArgs = {
      nativeBuildInputs = [ pkgs.shellcheck ];
      postCheck = ''
        shellcheck ${./fmt-pipe/test.sh}
        bash ${./fmt-pipe/test.sh} "$target"
      '';
    };
  };
  fmt =
    let
      formatters = [
        fmt-pipe
      ]
      ++ (with pkgs; [
        treefmt
        nixfmt
        prettier
        taplo
        shfmt
        shellcheck
        stylua
        ruff
        gnused
      ]);
    in
    pkgs.writeShellApplication {
      name = "fmt";
      runtimeInputs = formatters;
      text = ''treefmt "$@"'';
      passthru = { inherit formatters; };
    };

  installer-vm = script "installer-vm" (with pkgs; [
    qemu_kvm
    git
  ]) { "@ovmf@" = "${pkgs.OVMF.fd}"; };

  # What enters Claude Code's context per plugin, session and subagent spawn
  # (docs/agents.md). Read-only; tested while built. nix from the system.
  agents-context = pkgs.writeShellApplication {
    name = "agents-context";
    runtimeInputs = with pkgs; [
      jq
      yq-go
      coreutils
      findutils
      gnused
      # what the plugins' hooks call
      nodejs
      python3
    ];
    text = builtins.readFile ./agents-context/agents-context.sh;
    derivationArgs = {
      nativeBuildInputs = [ pkgs.shellcheck ];
      postCheck = ''
        shellcheck ${./agents-context/test.sh}
        bash ${./agents-context/test.sh} "$target"
      '';
    };
  };

  # Review before switch: what changed since the running system was built
  # (docs/agent-isolation.md). No git on purpose; nix from the system.
  switch-review = script "switch-review" (with pkgs; [
    diffutils
    findutils
    coreutils
    jq
  ]) { "@nh@" = "${pkgs.nh}"; };
}
