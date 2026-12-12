{
  description = "Custom config for myself";
  inputs = {
    hardware = {
      url = "github:nixos/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    systems.url = "github:nix-systems/default-linux";
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    sops-nix = {
      url = "github:mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    stylix = {
      url = "github:danth/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    impermanence = {
      url = "github:nix-community/impermanence";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # The sops-encrypted secrets: the local checkout of the private repository
    # flodet-me/.nix-secrets (docs/secrets.md, ADR 0015), so evaluating never
    # needs the network; GitHub is only its git remote. CI and jails override
    # it with ./secrets-stub, and the weekly update
    # (.github/workflows/security.yml) names every other input instead.
    secrets = {
      url = "git+file:///home/flodet/.nix-secrets";
      flake = false;
    };
  };
  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      systems,
      ...
    }@inputs:
    let
      inherit (self) outputs;
      inherit (nixpkgs) lib;
      # The one user of all machines (home/<username>/<host>, host.user)
      username = "flodet";
      # A file of the secrets input (path relative to its root), copied alone
      # into the store: "${inputs.secrets}/..." would make a closure carry the
      # whole input, every other host's secrets included.
      fromSecrets =
        rel:
        builtins.path {
          path = "${inputs.secrets}/${rel}";
          name = baseNameOf rel;
        };

      mkHost =
        {
          host,
          user ? false,
        }:
        lib.nixosSystem {
          specialArgs = { inherit inputs outputs fromSecrets; };
          modules = [
            ./hosts/${host}
            (
              { config, ... }:
              {
                host.user = username;
                # What it was built from: `nixos-version --configuration-revision`
                # and /run/current-system/flake-source, compared by switch-review.
                # switch-review builds `path:<store path>`, which carries a clean
                # tree's rev but no dirtyRev: a dirty tree records its narHash.
                # install-host's copy names the installer stick's revision: its own
                # (a narHash, the lock differs) would rebuild everything that
                # embeds it, offline impossible (installer/install-host.sh).
                system.configurationRevision =
                  if builtins.pathExists ./.install-revision then
                    lib.fileContents ./.install-revision
                  else
                    self.rev or self.dirtyRev or self.narHash or null;
                # Workstations only: a server needs no copy of the repository
                # (switch-review is local).
                system.systemBuilderCommands = lib.mkIf (config.host.role == "workstation") ''
                  ln -s ${self} $out/flake-source
                '';
              }
            )
          ]
          ++ lib.optionals user [
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.extraSpecialArgs = { inherit inputs outputs; };
              home-manager.users.${username} = import ./home/${username}/${host};
            }
          ];
        };

      # Offline installer ISO (installer/, docs/installer.md). Not a host.
      installer = lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = { inherit inputs outputs; };
        modules = [ ./installer ];
      };
      pkgsFor = lib.genAttrs (import systems) (
        system:
        import nixpkgs {
          inherit system;
          config.allowUnfree = true;
        }
      );
      forEachSystem = f: lib.genAttrs (import systems) (system: f pkgsFor.${system});
    in
    {
      overlays = import ./overlays { inherit inputs; };
      packages =
        lib.recursiveUpdate
          (forEachSystem (
            pkgs:
            import ./pkgs { inherit pkgs; }
            // import ./scripts { inherit pkgs; }
            // {
              # what `nix run .#portable` writes into portable/
              portable-tree = pkgs.callPackage ./home/flodet/_shared/components/portable.nix { };
            }
          ))
          {
            x86_64-linux.installer-iso = installer.config.system.build.isoImage;
            x86_64-linux.install-host = installer.config.system.build.installHost;
          };
      # `nix run .#check` / `.#gate` / `.#portable` from the repository root
      # (docs/testing.md, portable/README.md)
      apps = forEachSystem (
        pkgs:
        lib.genAttrs [ "check" "gate" "portable" ] (name: {
          type = "app";
          program = lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.${name};
          inherit (self.packages.${pkgs.stdenv.hostPlatform.system}.${name}) meta;
        })
      );
      devShells = forEachSystem (pkgs: import ./shell.nix { inherit pkgs; });
      # treefmt with every formatter (treefmt.toml, scripts/default.nix)
      formatter = forEachSystem (pkgs: self.packages.${pkgs.stdenv.hostPlatform.system}.fmt);
      checks = forEachSystem (pkgs: {
        # Fail if `nix fmt` would change a file (or a file has no formatter).
        # A writable copy: treefmt runs the formatters, then compares. Then
        # again among config files above the tree and in HOME: they must not
        # change the result (treefmt.toml).
        formatting =
          pkgs.runCommand "formatting"
            { nativeBuildInputs = [ self.packages.${pkgs.stdenv.hostPlatform.system}.fmt ]; }
            ''
              mkdir foreign
              cp -r --no-preserve=mode ${self} foreign/src
              cd foreign/src
              HOME=$TMPDIR fmt --ci --walk filesystem
              bash ${./scripts/fmt/foreign-configs.sh} ..
              echo "==> again among foreign config files (scripts/fmt/foreign-configs.sh)"
              HOME=$TMPDIR/foreign/home XDG_CONFIG_HOME=$TMPDIR/foreign/home/.config fmt --ci --walk filesystem
              touch $out
            '';
        # Builds all workflow scripts (runs shellcheck via writeShellApplication),
        # the switch-review diff test, winvm's test (pkgs/winvm/test.nix) and
        # ux-drive's (pkgs/ux-drive/test.nix).
        scripts =
          let
            scripts = import ./scripts { inherit pkgs; };
          in
          pkgs.linkFarm "scripts-check" (
            lib.mapAttrsToList (name: drv: {
              inherit name;
              path = drv;
            }) scripts
            ++ [
              {
                name = "switch-review-test";
                path = import ./scripts/switch-review/test.nix {
                  inherit pkgs;
                  inherit (scripts) switch-review;
                };
              }
              {
                name = "winvm-test";
                path = pkgs.callPackage ./pkgs/winvm/test.nix { inherit (import ./pkgs { inherit pkgs; }) winvm; };
              }
              {
                # Claude Code's agents and skills: valid frontmatter, preloaded skills exist
                name = "claude-frontmatter-test";
                path = pkgs.runCommand "claude-frontmatter" { nativeBuildInputs = [ pkgs.yq-go ]; } ''
                  bash ${./home/flodet/_shared/components/claude-code/frontmatter-test.sh} \
                    ${./home/flodet/_shared/components/claude-code}
                  touch $out
                '';
              }
              {
                # G-21 Generic: the shared texts name no programming language, Codex's
                # AGENTS.md (the desktop's, as generated) holds the shared rules and no
                # Claude Code name
                name = "claude-generic-test";
                path = pkgs.runCommand "claude-generic" { } ''
                  bash ${./home/flodet/_shared/components/claude-code/generic-test.sh} \
                    ${./home/flodet/_shared/components/claude-code} \
                    ${
                      pkgs.writeText "codex-AGENTS.md"
                        self.nixosConfigurations.desktop.config.home-manager.users.flodet.home.file.".codex/AGENTS.md".text
                    } \
                    ${./home/flodet/_shared/components/opencode/test.sh}
                  touch $out
                '';
              }
              {
                name = "ux-drive-test";
                path = pkgs.callPackage ./pkgs/ux-drive/test.nix {
                  inherit (import ./pkgs { inherit pkgs; }) ux-drive;
                };
              }
            ]
          );
        # Fail if a secrets file (of the secrets input or the stub) is (partly)
        # unencrypted, or if one is in this public repository outside the stub.
        sops-encrypted = pkgs.runCommand "sops-encrypted" { } ''
          status=0
          stray=$(cd ${self} && find . -name '*secrets.yaml' -not -path './secrets-stub/*')
          if [ -n "$stray" ]; then
            echo "secrets files belong in the secrets repository (docs/secrets.md):"; echo "$stray"; status=1
          fi
          for f in $(find ${inputs.secrets} ${self}/secrets-stub -name '*secrets.yaml'); do
            if ! grep -q '^    mac: ENC\[' "$f"; then
              echo "$f: not a sops file"; status=1
            elif grep -vE '^(sops:|[[:space:]]|#|$)' "$f" | grep -v ': ENC\['; then
              echo "$f: plaintext values above"; status=1
            fi
          done
          [ "$status" = 0 ] && touch $out
          exit $status
        '';
        # Neovim with the desktop's home-manager config: the cheat sheets, editing, git, formatting,
        # a project's hooks (language server, debugger, tests, build) with fakes (docs/neovim.md).
        neovim =
          let
            hm = self.nixosConfigurations.desktop.config.home-manager.users.flodet;
          in
          pkgs.runCommand "neovim-check"
            {
              # git: gitsigns stops at a "Press ENTER" prompt without it;
              # treefmt, stylua, nixfmt, typos-lsp, markdownlint-cli2: what a project's dev shell brings
              nativeBuildInputs = [
                pkgs.tmux
                pkgs.git
                pkgs.treefmt
                pkgs.stylua
                pkgs.nixfmt
                pkgs.typos-lsp
                pkgs.markdownlint-cli2
              ];
            }
            ''
              export HOME=$TMPDIR/home
              export XDG_CONFIG_HOME=$HOME/.config XDG_DATA_HOME=$HOME/.local/share XDG_STATE_HOME=$HOME/.local/state
              mkdir -p $XDG_CONFIG_HOME $XDG_DATA_HOME/nvim/site/pack
              ln -s ${hm.xdg.dataFile."nvim/site/pack/hm".source} $XDG_DATA_HOME/nvim/site/pack/hm
              cd $TMPDIR
              timeout 300 bash ${./home/flodet/_shared/components/neovim/test.sh} \
                ${hm.programs.neovim.finalPackage}/bin/nvim ${hm.xdg.configFile."nvim/init.lua".source}
              touch $out
            '';
        # A project's Neovim plugins from its dev shell (NVIM_PROJECT_PACKS), with a dummy pack (docs/neovim.md).
        neovim-packs =
          let
            hm = self.nixosConfigurations.desktop.config.home-manager.users.flodet;
          in
          pkgs.runCommand "neovim-packs-check" { } ''
            export HOME=$TMPDIR/home
            export XDG_DATA_HOME=$HOME/.local/share
            mkdir -p $XDG_DATA_HOME/nvim/site/pack
            ln -s ${hm.xdg.dataFile."nvim/site/pack/hm".source} $XDG_DATA_HOME/nvim/site/pack/hm
            cd $TMPDIR
            timeout 300 bash ${./home/flodet/_shared/components/neovim/packs-test.sh} \
              ${hm.programs.neovim.finalPackage}/bin/nvim ${hm.xdg.configFile."nvim/init.lua".source}
            touch $out
          '';
        # opencode as installed on the desktop, offline against a fake server,
        # with the home-manager config and with the portable copy: the
        # configured address (QWEN_BASE_URL's, or the default written in) and
        # model only, no other host, the global rules, the factory agents and
        # skill, git push blocked, no Nix store or home path in the portable
        # copy (docs/opencode.md).
        opencode =
          let
            hm = self.nixosConfigurations.desktop.config.home-manager.users.flodet;
            dir = ./home/flodet/_shared/components/opencode;
            opencode = lib.findFirst (
              p: lib.getName p == "opencode"
            ) (throw "opencode is not in home.packages") hm.home.packages;
            # ~/.config/opencode as home-manager links it: config, rules, agents, skills
            home = pkgs.linkFarm "opencode-config" (
              lib.mapAttrsToList (name: file: {
                name = lib.removePrefix "opencode/" name;
                path = file.source;
              }) (lib.filterAttrs (name: _: lib.hasPrefix "opencode/" name) hm.xdg.configFile)
            );
            run = mode: tree: ''
              echo "=== opencode with the ${mode} config"
              mkdir $TMPDIR/${mode}
              cd $TMPDIR/${mode}
              export HOME=$PWD/home
              export XDG_CONFIG_HOME=$HOME/.config XDG_DATA_HOME=$HOME/.local/share XDG_STATE_HOME=$HOME/.local/state XDG_CACHE_HOME=$HOME/.cache
              mkdir -p $HOME
              bash ${dir}/test.sh ${lib.getExe opencode} ${lib.getExe opencode.unwrapped} ${tree} \
                ${dir}/fake-openai.py ${opencode}/share/config.json ${mode}
            '';
          in
          pkgs.runCommand "opencode-check"
            {
              nativeBuildInputs = [
                (pkgs.python3.withPackages (ps: [ ps.jsonschema ]))
                pkgs.jq
                pkgs.git
              ];
            }
            ''
              ${run "home" home}
              ${run "portable" "${self.packages.${pkgs.stdenv.hostPlatform.system}.portable-tree}/opencode"}
              touch $out
            '';
        # portable/ (the configs to copy by hand) is what packages.portable-tree
        # builds now: fix with `nix run .#portable` (portable/README.md).
        portable = pkgs.runCommand "portable-check" { nativeBuildInputs = [ pkgs.diffutils ]; } ''
          diff -r --exclude=README.md ${./portable} ${
            self.packages.${pkgs.stdenv.hostPlatform.system}.portable-tree
          } ||
            { echo "portable/ differs from its sources: run nix run .#portable and commit portable/"; exit 1; }
          touch $out
        '';
        # pi as installed on the desktop, offline against opencode's fake
        # server on the Qwen server's address: the model, the request body,
        # every thinking level, a tool call, no other host (docs/pi.md).
        pi =
          let
            hm = self.nixosConfigurations.desktop.config.home-manager.users.flodet;
            dir = ./home/flodet/_shared/components/pi;
            qwen = import ./home/flodet/_shared/components/qwen-server.nix;
            pi = lib.findFirst (p: lib.getName p == "pi") (throw "pi is not in home.packages") hm.home.packages;
            file = name: hm.home.file.".pi/agent/${name}".source;
            author =
              (lib.importJSON ./home/flodet/_shared/components/claude-code/settings.json).env.GIT_AUTHOR_NAME;
          in
          pkgs.runCommand "pi-check"
            {
              nativeBuildInputs = [
                pkgs.python3
                pkgs.jq
                pkgs.git
              ];
            }
            ''
              export HOME=$TMPDIR/home
              bash ${dir}/test.sh ${lib.getExe pi} ${file "models.json"} ${file "settings.json"} \
                ${./home/flodet/_shared/components/opencode/fake-openai.py} ${qwen.url} ${qwen.modelId} \
                ${lib.escapeShellArg author}
              touch $out
            '';
        # VM test: what a repository jail can see and do (docs/jail.md).
        jail = pkgs.testers.runNixOSTest (import ./pkgs/jail/test.nix { inherit home-manager; });
        # VM test: ux-drive drives a GTK window in a headless compositor (pkgs/ux-drive).
        ux-drive-desktop = pkgs.testers.runNixOSTest ./pkgs/ux-drive/desktop-test.nix;
        # The initrd's impermanence rollback on a btrfs image (NixOS VM)
        impermanence-rollback = pkgs.testers.runNixOSTest ./hosts/_shared/components/impermanence/rollback-test.nix;
      });
      # Machines. `user` adds home-manager (home/<username>/<host>).
      nixosConfigurations = {
        desktop = mkHost {
          host = "desktop";
          user = true;
        };
        laptop = mkHost {
          host = "laptop";
          user = true;
        };
        moon = mkHost { host = "moon"; };
        vps = mkHost { host = "vps"; }; # cloud server template (docs/cloud.md)
      };
    };
}
