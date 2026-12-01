{
  config,
  lib,
  pkgs,
  ...
}:
# Declarative Claude Code plugins, skills and MCP servers, see
# docs/claude-code.md. ~/.claude/settings.json stays a normal writable file
# (Claude Code writes to it); every activation (install, switch) merges
# ./settings.json and the plugin keys below into it, so those keys are owned
# by Nix: changes made in Claude Code (/model, /permissions) to them are
# reverted on the next switch. Other keys stay Claude's.
# The system half (claude-code itself, nix-ld libs for downloaded
# browsers) is hosts/_shared/components/claude-code.nix.
let
  # Marketplaces: name -> GitHub repo. The name must match the marketplace's
  # own `name` in its .claude-plugin/marketplace.json.
  marketplaces = {
    ponytail = "DietrichGebert/ponytail";
    impeccable = "pbakaus/impeccable";
    agricidaniel-claude-obsidian = "AgriciDaniel/claude-obsidian";
    frontend-slides = "zarazhangrui/frontend-slides";
  };

  # Plugins as <plugin>@<marketplace>. `claude-plugins-official` is built in.
  # One plugin per job; docs/claude-code.md says which to use when. Local
  # only: nothing that needs an online service or subscription at runtime.
  plugins = [
    "ponytail@ponytail" # smallest change, review
    "claude-obsidian@agricidaniel-claude-obsidian" # the shared brain: ~/brain, see `brain` below
    "frontend-slides@frontend-slides"
  ];

  # Installed but off by default; a project turns one on in its own
  # .claude/settings.json (`enabledPlugins`), project settings win.
  optInPlugins = [
    # UI design + anti-pattern detector (successor of frontend-design); its hooks
    # run on every edit and turn end and download its engine on first use, so only
    # in UI projects.
    "impeccable@impeccable"
    # Its SessionStart hook (using-superpowers, 3.4 KB at every start, /clear and
    # compaction) and 15 skills, of which the factory replaces most; the agents
    # use the own test-first, debugging and verify skills (ADR 0012).
    "superpowers@claude-plugins-official"
    # Language servers (G-20's named exception): a project enables its own and
    # brings the server binary in its dev shell (docs/claude-code.md).
    "rust-analyzer-lsp@claude-plugins-official"
    "typescript-lsp@claude-plugins-official"
    "csharp-lsp@claude-plugins-official"
  ];

  # Non-sensitive plugin options (what /plugin configure stores).
  pluginConfigs = {
    "ponytail@ponytail".options = {
      ledger = true;
      sendNames = false; # no webhook is set; keep it that way
    };
  };

  # User-scope MCP servers. Playwright from nixpkgs ships its own browsers;
  # the official plugin's `npx @playwright/mcp` downloads ones NixOS can't run.
  mcpServers = {
    playwright = {
      type = "stdio";
      command = lib.getExe pkgs.playwright-mcp;
      args = [ ];
    };
  };

  # Pinned: its skill runs in every project and an unpinned install moved on its
  # own (a new Python rebuilt the venv). Raise it after reading the new SKILL.md;
  # the sync script cuts the "Graphify Cloud" section out of it.
  graphifyVersion = "0.9.120";

  # Also the interpreter graphify's uv tool venv is built on.
  python = pkgs.python3.withPackages (ps: [ ps.python-pptx ]); # frontend-slides PPTX import

  # One line under the prompt: model, folder and branch, context used, cost.
  statusline = pkgs.writeShellApplication {
    name = "claude-statusline";
    runtimeInputs = [
      pkgs.jq
      pkgs.git
    ];
    text = ''
      IFS=$'\t' read -r model dir ctx cost < <(jq -r '[
        .model.display_name,
        .workspace.current_dir,
        (.context_window.used_percentage // 0 | floor),
        (.cost.total_cost_usd // 0 | . * 100 | round / 100)
      ] | @tsv')
      branch=$(git -C "$dir" branch --show-current 2>/dev/null || true)
      badge=$(bash "$HOME/.claude/ponytail-statusline.sh" 2>/dev/null || true)
      printf '%s · %s%s · ctx %s%% · $%s %s' \
        "$model" "''${dir##*/}" "''${branch:+ ($branch)}" "$ctx" "$cost" "$badge"
    '';
  };

  # Desktop notification when Claude waits for you (permission, idle input).
  notify = pkgs.writeShellApplication {
    name = "claude-notify";
    runtimeInputs = [
      pkgs.jq
      pkgs.libnotify
    ];
    text = ''
      notify-send -a "Claude Code" "Claude Code" "$(jq -r '.message // "Waiting for you"')"
    '';
  };

  # Claude delegates an independent review to Codex; Codex never edits this
  # checkout. Its own CLI login and subscription remain separate from Claude's.
  codexReview = pkgs.writeShellApplication {
    name = "claude-codex-review";
    runtimeInputs = [ pkgs.codex ];
    text = ''
      if [ "$#" -ne 1 ]; then
        echo "Usage: claude-codex-review <review prompt>" >&2
        exit 2
      fi

      # --ask-for-approval is a global flag: `codex exec` rejects it
      # one prompt after --: no argument can become a codex option (--sandbox, -c, ...)
      exec codex --ask-for-approval never exec --sandbox read-only -- "$1"
    '';
  };

  # Preserve Codex's local project trust entries while owning stable defaults.
  codexToml = pkgs.writeText "codex-managed-config.toml" (builtins.readFile ./codex/config.toml);
  tomlkitPython = pkgs.python3.withPackages (ps: [ ps.tomlkit ]);
  codexConfigMergeScript = pkgs.writeText "merge-codex-config.py" (
    builtins.readFile ./codex/merge-config.py
  );
  codexConfigMerge = pkgs.writeShellApplication {
    name = "codex-config-merge";
    runtimeInputs = [ tomlkitPython ];
    text = ''
      python ${codexConfigMergeScript} "$1" "$2"
    '';
  };

  # Cross-project knowledge: one Obsidian vault, separate from the personal
  # notes vault, used by claude-obsidian from every project.
  brain = "${config.home.homeDirectory}/brain";
  settings = lib.importJSON ./settings.json;

  # Everything the activation merges into ~/.claude/settings.json.
  managed = settings // {
    env = settings.env // {
      CLAUDE_OBSIDIAN_VAULT = brain; # skills write here from any project
      CLAUDE_OBSIDIAN_SESSION_CONTEXT = "1"; # inject the vault's bounded wiki/hot.md at session start, /clear, compaction
      # Explicit consent is required because ~/brain is outside project roots.
      CLAUDE_OBSIDIAN_SESSION_CONTEXT_VAULT = brain;
    };
    extraKnownMarketplaces = lib.mapAttrs (_: repo: {
      source = {
        source = "github";
        inherit repo;
      };
    }) marketplaces;
    enabledPlugins = lib.genAttrs plugins (_: true) // lib.genAttrs optInPlugins (_: false);
    inherit pluginConfigs;
    statusLine = {
      type = "command";
      command = lib.getExe statusline;
    };
    hooks = {
      Notification = [
        {
          # only when Claude waits for you, not on auth or agent events
          matcher = "permission_prompt|idle_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input|quota_auto_resume_fired|quota_auto_resume_stale|quota_auto_resume_disabled";
          hooks = [
            {
              type = "command";
              command = lib.getExe notify;
            }
          ];
        }
      ];
    };
  };
  managedSettings = pkgs.writeText "claude-managed-settings.json" (builtins.toJSON managed);
  # Every Nix-owned object key: the activation deletes them before merging.
  ownedObjectKeys =
    let
      keys = lib.attrNames (lib.filterAttrs (_: lib.isAttrs) managed);
    in
    assert lib.all (k: lib.elem k keys) [
      "permissions"
      "worktree"
    ];
    keys;

  # Downloads/installs everything declared above; every step is idempotent.
  # Runs automatically (systemd user service below) and by hand.
  claude-plugins-sync = pkgs.writeShellApplication {
    name = "claude-plugins-sync";
    runtimeInputs = [
      pkgs.claude-code
      pkgs.coreutils
      pkgs.git
      pkgs.gnugrep
      pkgs.gnused
      pkgs.jq
      pkgs.uv
      python
    ];
    text = ''
      # One broken step (a renamed plugin, a flaky download) must not stop the
      # rest: failures are collected and reported at the end (non-zero exit).
      failed=()
      try() { "$@" || failed+=("$*"); }

      # ponytail only refreshes its status line script, it creates it only when no
      # statusLine is set (Nix sets one): seed it so the badge shows on a fresh install.
      try mkdir -p "$HOME/.claude"
      [ -e "$HOME/.claude/ponytail-statusline.sh" ] || try touch "$HOME/.claude/ponytail-statusline.sh"

      ${lib.concatMapStrings (repo: ''
        try claude plugin marketplace add ${repo}
      '') (lib.attrValues marketplaces)}
      ${lib.concatMapStrings (p: ''
        try claude plugin install ${p}
      '') (plugins ++ optInPlugins)}
      # an install may turn an opt-in plugin on; only one that is on is disabled
      # (disabling one that is off fails), so a failure here is a real one
      ${lib.concatMapStrings (p: ''
        if [ "$(jq -r '.enabledPlugins["${p}"] // false' "$HOME/.claude/settings.json" 2>/dev/null)" != false ]; then
          try claude plugin disable -s user ${p}
        fi
      '') optInPlugins}
      ${lib.concatStrings (
        lib.mapAttrsToList (name: server: ''
          claude mcp remove -s user ${name} >/dev/null 2>&1 || true
          try claude mcp add-json -s user ${name} ${lib.escapeShellArg (builtins.toJSON server)}
        '') mcpServers
      )}
      # graphify is a Python CLI that installs its own skill into ~/.claude/skills.
      # --reinstall when the venv's old Python was garbage-collected.
      reinstall=()
      "$HOME/.local/bin/graphify" --help >/dev/null 2>&1 || reinstall=(--reinstall)
      UV_PYTHON_DOWNLOADS=never try uv tool install "''${reinstall[@]}" --python ${lib.getExe python} graphifyy==${graphifyVersion}
      try "$HOME/.local/bin/graphify" install --platform claude
      # Its skill tells Claude to suggest the hosted Graphify Cloud: not here (local first).
      try sed -i '/^## Graphify Cloud (hosted)$/,/^---$/d' "$HOME/.claude/skills/graphify/SKILL.md"
      if grep -q "Graphify Cloud" "$HOME/.claude/skills/graphify/SKILL.md" 2>/dev/null; then
        failed+=("graphify SKILL.md still mentions Graphify Cloud after strip")
      fi

      if [ "''${#failed[@]}" -gt 0 ]; then
        echo "These steps FAILED (the rest was done; the service retries):" >&2
        printf '  %s\n' "''${failed[@]}" >&2
        exit 1
      fi
      echo "Done. Restart Claude Code to load new plugins."
    '';
  };
in
{
  # Tools the plugins' hooks, skills and scripts call at runtime.
  home.packages = [
    claude-plugins-sync
    codexReview # plain codex: its explicit read-only sandbox, also in a jail
    (pkgs.callPackage ./codex/wrapper.nix { }) # codex, in a jail with the jail profile
    python
    pkgs.nodejs # ponytail hooks, frontend-slides PDF export, npx-based MCP servers
    pkgs.uv # graphify
    pkgs.gh # your CLI, not Claude's: personal.md keeps Claude on local git
    pkgs.nixd # Nix LSP
    # Token tools (docs/claude-code.md, "Token tools")
    pkgs.ccusage
    pkgs.ast-grep
    pkgs.ux-drive # ux-reviewer drives TUIs, CLIs and desktop apps through it (pkgs/ux-drive)
  ];
  home.sessionPath = [ "$HOME/.local/bin" ]; # uv tool binaries (graphify)

  # Personal instructions for every session. A rules file, not
  # ~/.claude/CLAUDE.md, because graphify writes into that one.
  home.file.".claude/rules/personal.md".source = ./personal.md;
  # what to do in a repository jail (pkgs/jail): worded for $JAIL; also in Codex's AGENTS.md
  home.file.".claude/rules/jail.md".source = ./jail.md;
  # the machine (NixOS, the flake, impermanence, sandboxed builds): shared by every harness
  home.file.".claude/rules/machine.md".source = ./machine.md;
  # Codex's rules, generated from its own, personal.md, machine.md and jail.md
  home.file.".codex/AGENTS.md".text = import ./codex/agents-md.nix { inherit lib; };
  home.file.".codex/jail.config.toml".source = ./codex/jail.config.toml;

  # Goal -> merged code: the factory skill and its agents (docs/claude-code.md, "Factory").
  home.file.".claude/skills/factory/SKILL.md".source = ./skills/factory/SKILL.md;
  home.file.".claude/skills/consult-codex/SKILL.md".source = ./skills/consult-codex/SKILL.md;
  # The factory's planning stage, /grill-me (MIT: its LICENSE goes along).
  home.file.".claude/skills/grill-me/SKILL.md".source = ./skills/grill-me/SKILL.md;
  home.file.".claude/skills/grill-me/LICENSE".source = ./skills/grill-me/LICENSE;
  # test first, debugging, verify before reporting (MIT, from superpowers: LICENSE goes along; ADR 0012)
  home.file.".claude/skills/test-first/SKILL.md".source = ./skills/test-first/SKILL.md;
  home.file.".claude/skills/test-first/LICENSE".source = ./skills/test-first/LICENSE;
  home.file.".claude/skills/debugging/SKILL.md".source = ./skills/debugging/SKILL.md;
  home.file.".claude/skills/debugging/LICENSE".source = ./skills/debugging/LICENSE;
  home.file.".claude/skills/verify/SKILL.md".source = ./skills/verify/SKILL.md;
  home.file.".claude/skills/verify/LICENSE".source = ./skills/verify/LICENSE;
  home.file.".claude/agents/implementer.md".source = ./agents/implementer.md;
  home.file.".claude/agents/reviewer.md".source = ./agents/reviewer.md;
  home.file.".claude/agents/ux-reviewer.md".source = ./agents/ux-reviewer.md;

  home.activation.claudeCodeSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    settings="${config.home.homeDirectory}/.claude/settings.json"
    run mkdir -p "$(dirname "$settings")"
    tmp="$(mktemp)"
    if [ -s "$settings" ]; then current="$(cat "$settings")"; else current='{}'; fi
    # Nix-owned keys win; arrays are replaced as a whole, not merged. Delete
    # every Nix-owned object key first so entries removed in Nix don't linger.
    if printf '%s' "$current" | ${lib.getExe pkgs.jq} -s '(.[0] | del(${
      lib.concatMapStringsSep ", " (k: ".[${builtins.toJSON k}]") ownedObjectKeys
    })) * .[1]' - ${managedSettings} > "$tmp"; then
      run install -m 600 "$tmp" "$settings"
    else
      echo "claude-code: $settings is not valid JSON, left unchanged" >&2
    fi
    rm -f "$tmp"
  '';

  # Nix owns Codex's global defaults; project trust and unrelated local keys
  # stay in the writable config file. Authentication remains Codex-managed.
  home.activation.codexConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${lib.getExe codexConfigMerge} \
      "${config.home.homeDirectory}/.codex/config.toml" \
      "${codexToml}"
  '';

  # Runs at login and again whenever the declared lists change (new unit
  # file -> restarted on switch). Retries every 60 s, gives up after 10 starts
  # in an hour.
  systemd.user.services.claude-plugins-sync = {
    Unit = {
      Description = "Install declared Claude Code plugins and skills";
      # a broken plugin name must not retry forever
      StartLimitIntervalSec = 3600;
      StartLimitBurst = 10;
    };
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = lib.getExe claude-plugins-sync;
      Restart = "on-failure";
      RestartSec = 60;
    };
    Install.WantedBy = [ "default.target" ];
  };
}
