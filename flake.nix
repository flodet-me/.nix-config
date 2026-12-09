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
                # Claude Code's agents and skills: the frontmatter must parse as YAML
                # (a plain description with `: ` in it does not); an agent's preloaded
                # `skills:` exist: an own skill's directory, or <plugin>:<skill> of a
                # plugin default.nix declares (a missing one is dropped silently)
                name = "claude-frontmatter-test";
                path = pkgs.runCommand "claude-frontmatter" { nativeBuildInputs = [ pkgs.yq-go ]; } ''
                  scan() {
                    for f in "$1"/{agents/*.md,skills/*/SKILL.md}; do
                      sed -n '2,/^---$/p' "$f" | sed '$d' | yq -e '.name and .description' >/dev/null \
                        || { echo "$f: frontmatter is not valid YAML with a name and a description"; return 1; }
                    done
                    for f in "$1"/agents/*.md; do
                      for s in $(sed -n '2,/^---$/p' "$f" | sed '$d' | yq -r '.skills // [] | .[]'); do
                        case $s in
                          *:*) grep -q "\"''${s%%:*}@" "$1/default.nix" ;;
                          *) [ -r "$1/skills/$s/SKILL.md" ] ;;
                        esac || { echo "$f: preloaded skill $s does not exist"; return 1; }
                      done
                    done
                  }
                  dir=${./home/flodet/_shared/components/claude-code}
                  scan $dir
                  # the scan itself: a typo in a preloaded skill fails
                  cp -r $dir mutant && chmod -R u+w mutant
                  sed -i 's/^  - verify$/  - verfiy/' mutant/agents/implementer.md
                  grep -q '^  - verfiy$' mutant/agents/implementer.md
                  ! scan mutant >/dev/null || { echo "scan passes a missing preloaded skill"; exit 1; }
                  touch $out
                '';
              }
              {
                # G-21 Generic: Claude Code's and Codex's shared rules, agents, skills and
                # settings name no programming language or language tool (a project names
                # its own); the word list is checks.opencode's, the one exemption too
                # (ux-reviewer's ```js snippets run in the browser, ADR 0011). Codex's
                # AGENTS.md is scanned as generated (the desktop's), and must hold each
                # rules block, machine.md and jail.md verbatim, and no Claude Code name.
                name = "claude-generic-test";
                path = pkgs.runCommand "claude-generic" { } ''
                  src=${./home/flodet/_shared/components/claude-code}
                  codex=${
                    pkgs.writeText "codex-AGENTS.md"
                      self.nixosConfigurations.desktop.config.home-manager.users.flodet.home.file.".codex/AGENTS.md".text
                  }
                  cp -r $src dir && chmod -R u+w dir && cp $codex dir/codex/AGENTS.md
                  languages=$(sed -n "s/^languages='\(.*\)'$/\1/p" ${./home/flodet/_shared/components/opencode/test.sh})
                  [ -n "$languages" ] || { echo "no languages= line in opencode/test.sh"; exit 1; }
                  # the language names in the shared texts under $1; a missing file (or a
                  # glob that matches nothing) fails
                  scan() {
                    for f in "$1"/{personal,machine,jail}.md "$1"/agents/*.md "$1"/skills/*/SKILL.md \
                      "$1"/codex/AGENTS.md "$1"/settings.json; do
                      [ -r "$f" ] || { echo "missing $f" >&2; return 1; }
                      if [ "$f" = "$1/agents/ux-reviewer.md" ]; then sed '/^```js$/,/^```$/d' "$f"; else cat "$f"; fi |
                        grep -noiE "(^|[^[:alnum:]_])($languages)([^[:alnum:]_]|\$)" | sed "s|^|''${f#"$1"/}:|" || true
                    done
                  }
                  named=$(scan dir) || exit 1
                  [ -z "$named" ] || { echo "language names in the shared texts: $named"; exit 1; }
                  # Codex's rules: one anchor per block, the shared facts verbatim
                  for anchor in '## Deciding' 'Decided by: agent' 'Ask me only about' '## Done' 'never claim success' \
                    '## Data' 'migrations must be reversible' '## Code' 'warnings clean' '## Knowledge' \
                    'holds everything about itself' 'Answer in the language of my message' 'never globally'; do
                    grep -qF -- "$anchor" $codex || { echo "codex/AGENTS.md has no '$anchor'"; exit 1; }
                  done
                  for f in machine.md jail.md; do
                    [[ "$(cat $codex)" == *"$(cat $src/$f)"* ]] || { echo "codex/AGENTS.md lacks $f verbatim"; exit 1; }
                  done
                  # Claude Code's names (case-sensitive words: AGENTS.md, "Agents may" stay legal)
                  claude_names() {
                    grep -noE "(^|[^[:alnum:]_])(mcp__[a-z_]*|subagent_type|SendMessage|run_in_background|Agent|Skill|superpowers|consult-codex|grill-me|brainstorming|advisor|Auto memory|[.]claude/[[:alnum:]_./-]*)([^[:alnum:]_]|\$)" "$1" || true
                  }
                  names=$(claude_names $codex)
                  [ -z "$names" ] || { echo "Claude Code names in codex/AGENTS.md: $names"; exit 1; }
                  cat $codex >codex-mutant && echo 'Use the Agent tool with run_in_background.' >>codex-mutant
                  [ -n "$(claude_names codex-mutant)" ] || { echo "claude_names misses the Agent tool"; exit 1; }
                  # each mutant line, then the names it must yield
                  for m in 'plan with grill-me; ask the advisor|grill-me advisor' 'read ~/.claude/skills/x/SKILL.md|.claude/'; do
                    cat $codex >codex-mutant && echo "''${m%|*}" >>codex-mutant
                    found=$(claude_names codex-mutant)
                    for n in ''${m#*|}; do
                      [[ $found == *"$n"* ]] || { echo "claude_names misses $n in: ''${m%|*}"; exit 1; }
                    done
                  done
                  # the scan itself: a js fence is exempt in ux-reviewer.md only, a missing file fails
                  cp -r dir mutant
                  printf '\n```js\nnpm test\n```\n' >>mutant/skills/consult-codex/SKILL.md
                  [ -n "$(scan mutant)" ] || { echo "scan misses a js fence outside ux-reviewer.md"; exit 1; }
                  rm mutant/jail.md
                  ! scan mutant >/dev/null 2>&1 || { echo "scan passes with a file missing"; exit 1; }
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
