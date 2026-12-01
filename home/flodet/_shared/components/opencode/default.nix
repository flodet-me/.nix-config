{
  config,
  lib,
  pkgs,
  ...
}:
# opencode, a second coding agent next to Claude Code, on Qwen3.8-27B: a
# self-hosted server or, for now, Hetzner's free hosted experiment
# (docs/opencode.md, ADR 0009; its rules and agents: ADR 0011). Nix owns its
# global config: read-only links in ~/.config/opencode (the directory itself
# stays opencode's; agents/ and skills/ go next to them the same way). The checks.opencode flake check runs
# exactly this package and config against a fake server.
let
  # Placeholder: the Qwen server's OpenAI-compatible endpoint. The only place
  # it is set; change it here (docs/opencode.md, "The server").
  qwenURL = "http://qwen:8000/v1";
  # the provider every session, title and agent uses (opencode.provider)
  active =
    {
      qwen = "qwen/Qwen/Qwen3.8-27B";
      hetzner-experiment = "hetzner-experiment/Qwen3.8-27B";
    }
    .${config.opencode.provider};
  # the key of the hosted provider: in the user's shell only (docs/opencode.md, "Hosted Qwen")
  hetznerKey = "HETZNER_API_KEY";
  # Assumed, not sourced: the context the server will run (its vLLM
  # `--max-model-len` must be at least this). 262144 is only the model's
  # maximum in an unverified vLLM recipe; a 27B model on one GPU serves less.
  # opencode 2.3 compacts at context - max(15%, 16000) tokens (read from its
  # bundled code, not tried); a reply is at most `output`, so the two fit.
  # checks.opencode keeps the generated rules, largest agent and factory
  # skill within a fifth of it (docs/opencode.md, "The server"; ADR 0011).
  context = 65536;
  output = 16000;
  # the same model on both providers; tool calling is unverified on Hetzner's
  qwenModel = {
    name = "Qwen3.8 27B";
    limit = { inherit context output; };
    capabilities = {
      tools = true;
      reasoning.supported = true;
    };
  };

  home = config.home.homeDirectory;
  # agents, factory skill and rules from Claude Code's files
  generated = import ./from-claude.nix {
    inherit lib;
    model = active;
  };

  # Hard denies: Claude Code's deny list (claude-code/settings.json), so both
  # agents refuse the same commands and paths, plus what the personal rules
  # reserve for a human. As `policies`, which no project config, agent or
  # "allow always" can lift (permissions can). `.env` reads ask instead.
  claudeDeny = (lib.importJSON ../claude-code/settings.json).permissions.deny;
  path =
    p:
    lib.replaceStrings [ "**" ] [ "*" ] (
      if lib.hasPrefix "//" p then
        lib.removePrefix "/" p
      else if lib.hasPrefix "~/" p then
        "${home}/${lib.removePrefix "~/" p}"
      else
        p
    );
  fromClaude =
    rule:
    let
      m = builtins.match "([A-Za-z]+)\\((.*)\\)" rule;
      tool = builtins.elemAt m 0;
      pattern = builtins.elemAt m 1;
    in
    if m == null then
      throw "opencode: cannot read Claude rule ${rule}"
    else if tool == "Bash" then
      [ "shell:${pattern}" ]
    else if tool == "Read" && !lib.hasInfix ".env" pattern then
      [ "read:${path pattern}" ]
    else if tool == "Edit" then
      [ "edit:${path pattern}" ]
    else
      [ ];
  # ` *` also matches the bare command
  reserved = map (c: "shell:${c} *") [
    "git push"
    "nixos-rebuild"
    "nh"
    "sops"
    "sops-sync"
    "sops-register-host"
    "nix flake update"
    "sudo"
    "make-installer-stick"
    "provision-server"
    # the service's own settings (service.json next to the config): its
    # environment (the wrapper's switches), bind address, remote access
    "opencode service set"
    "opencode service unset"
    "opencode upgrade"
  ];
  # its own config: an opencode.jsonc next to opencode.json would be loaded
  # too and could change settings (not policies: the first-loaded file's
  # policy wins), as Claude's own Edit denies keep Claude off its settings
  # (and from a session in ~/.config, its config files by name)
  ownConfig = [
    "edit:${config.xdg.configHome}/opencode/*"
    "edit:opencode/opencode.json*"
    "edit:opencode/service.json"
  ];
  # opencode matches a file inside the session's directory or its git
  # worktree by its path relative to that directory (core/src/file-access.ts),
  # so an absolute rule also gets the forms the path takes there: the whole
  # path from / (`home/flodet/.ssh/*`) and each suffix that starts at a dot
  # component (`.ssh/*`, `.config/gh/*`, `.netrc`), each also after `../`
  # (`*../.ssh/*`). Never a plain suffix (`agents/*`, `secrets/*`): that
  # would deny ordinary project folders, and a project cannot lift a policy.
  relative =
    rule:
    let
      m = builtins.match "([a-z]+):/(.*)" rule;
      action = builtins.elemAt m 0;
      parts = lib.splitString "/" (builtins.elemAt m 1);
      # the whole path only from 3 components: `etc/*` is a project folder too
      starts = lib.filter (
        k: (k == 0 && builtins.length parts >= 3) || lib.hasPrefix "." (builtins.elemAt parts k)
      ) (lib.range 0 (builtins.length parts - 1));
      suffixes = map (k: lib.concatStringsSep "/" (lib.drop k parts)) starts;
    in
    if m == null then
      [ rule ]
    else
      [ rule ]
      ++ lib.concatMap (s: [
        "${action}:${s}"
        "${action}:*../${s}"
      ]) suffixes;
  denied = lib.unique (
    lib.concatMap relative (lib.concatMap fromClaude claudeDeny ++ reserved ++ ownConfig)
  );

  settings = {
    "$schema" = "https://opencode.ai/config.json";
    providers = {
      qwen = {
        name = "Qwen (self-hosted)";
        package = "@opencode/ai/providers/openai-compatible";
        settings.baseURL = qwenURL;
        models."Qwen/Qwen3.8-27B" = qwenModel;
      };
      # not `hetzner`: that id would merge with opencode's catalog entry and its other models
      hetzner-experiment = {
        name = "Hetzner (free experiment until 2026-12-08)";
        package = "@opencode/ai/providers/openai-compatible";
        env = [ hetznerKey ]; # sent as `Authorization: Bearer`; without it, none
        settings.baseURL = "https://inference.hetzner.com/v1";
        models."Qwen3.8-27B" = qwenModel;
      };
    };
    model = active;
    agents.title.model = active; # session titles (V1: small_model)
    update = "disable";
    share = "disabled";
    websearch = false;
    policies = [
      {
        action = "provider.use";
        resource = "*";
        effect = "deny";
      }
      {
        action = "provider.use";
        resource = "qwen";
        effect = "allow";
      }
      {
        action = "provider.use";
        resource = "hetzner-experiment";
        effect = "allow";
      }
      {
        # no OpenCode Console or other account
        action = "integration.connect";
        resource = "*";
        effect = "deny";
      }
      {
        action = "websearch.use";
        resource = "*";
        effect = "deny";
      }
    ]
    ++ map (resource: {
      action = "tool.use";
      inherit resource;
      effect = "deny";
    }) denied;
    # Everything else is allowed (opencode's default), as in Claude Code.
    permissions =
      map
        (
          { action, resource }:
          {
            inherit action resource;
            effect = "ask";
          }
        )
        [
          {
            action = "external_directory";
            resource = "*";
          }
          {
            action = "webfetch";
            resource = "*";
          }
          {
            action = "read";
            resource = "*.env";
          }
          {
            action = "read";
            resource = "*.env.*";
          }
        ]
      ++ [
        {
          action = "read";
          resource = "*.env.example";
          effect = "allow";
        }
      ];
    # Playwright from nixpkgs, with its own browsers (as for Claude Code).
    mcp.servers.playwright = {
      type = "local";
      command = [ (lib.getExe pkgs.playwright-mcp) ];
    };
  };
in
{
  # The switch: the hosted experiment for now; "qwen" is the self-hosted
  # server. checks.opencode runs both (docs/opencode.md, "Hosted Qwen").
  options.opencode.provider = lib.mkOption {
    type = lib.types.enum [
      "qwen"
      "hetzner-experiment"
    ];
    default = "hetzner-experiment";
    description = "The provider of opencode's default model, session titles and agents.";
  };

  config.home.packages = [
    (pkgs.callPackage ./wrapper.nix {
      # every opencode session (TUI, `!` commands, run, the background
      # service) commits as the agent, unsigned, as Claude Code does: its git
      # environment; a running service takes it after `opencode service restart`
      env =
        lib.filterAttrs (n: _: lib.hasPrefix "GIT_" n)
          (lib.importJSON ../claude-code/settings.json).env;
      requireEnv = lib.optional (config.opencode.provider == "hetzner-experiment") hetznerKey;
    })
  ];

  config.xdg.configFile = {
    "opencode/opencode.json".text = builtins.toJSON settings;
    # The personal rules, from the same file as Claude Code's.
    "opencode/AGENTS.md".text = generated.rules;
    # grill-me is adapted from MIT-licensed text: its notice goes along
    "opencode/skills/grill-me/LICENSE".source = ../claude-code/skills/grill-me/LICENSE;
  }
  // lib.mapAttrs' (
    name: text: lib.nameValuePair "opencode/agents/${name}.md" { inherit text; }
  ) generated.agents
  // lib.mapAttrs' (
    name: text: lib.nameValuePair "opencode/skills/${name}/SKILL.md" { inherit text; }
  ) generated.skills;
}
