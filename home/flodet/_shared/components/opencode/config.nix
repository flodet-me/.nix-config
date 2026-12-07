# opencode's global config files, for home-manager (default.nix) and the
# portable copy (portable.nix, packages.opencode-portable): one set of values
# (docs/opencode.md; ADR 0009, 0011, 0013).
# Inputs: `lib`; `portable`: true for the copy for any system (the server's
# default address written in, deny rules under `~/`, the rules without this
# machine's and the jail's, no MCP server); false for home-manager's (the
# address from `urlVar`, deny rules under `home` and `configHome`, the
# Playwright MCP server `playwright`, a command).
# Output: { files.<path> = text or a file to copy; url; urlVar; }: <path>
# relative to opencode's config directory; `url`, llama-server's address as
# docs/opencode.md runs it; `urlVar`, the variable home-manager's config reads
# the address from (the wrapper defaults it to `url`).
{
  lib,
  portable,
  home ? "~",
  configHome ? "~/.config",
  playwright ? null,
}:
let
  # llama-server on loopback (docs/opencode.md, "Local Qwen 4"); its
  # `--alias` is the model id it answers in /v1/models
  url = "http://127.0.0.1:8080/v1";
  urlVar = "QWEN_BASE_URL";
  modelId = "qwen4-35b-a3b";
  active = "qwen/${modelId}";
  # Assumed, not sourced: the context the server runs (llama-server's
  # `--ctx-size` in docs/opencode.md must be at least this); far below the
  # model's 1M, as prompt processing on a consumer GPU with the experts in
  # system RAM is the limit, not the cache.
  # opencode 2.3 compacts at context - max(15%, 16000) tokens (read from its
  # bundled code, not tried) and asks each step for at most `output` tokens,
  # less when the context has less room (session/model-request.ts,
  # outputLimit). Reasoning counts against `output`: a write-up saw 8192
  # used up by thinking alone, so 32768.
  # checks.opencode keeps the generated rules, largest agent and factory
  # skill within a fifth of it (docs/opencode.md, "Local Qwen 4"; ADR 0011).
  context = 65536;
  output = 32768;
  qwenModel = {
    name = "Qwen4 35B-A3B";
    limit = { inherit context output; };
    capabilities = {
      tools = true;
      reasoning.supported = true;
      # no image input: llama-server runs without the vision projector (--no-mmproj)
      input = [ "text" ];
      output = [ "text" ];
    };
    compatibility = {
      # llama-server --reasoning-format deepseek streams the thinking as
      # reasoning_content; named, opencode also sends it back with the
      # assistant's turns (ai/src/protocols/openai-chat.ts)
      reasoningField = "reasoning_content";
      # opencode sends max_completion_tokens to a provider it does not know
      maxTokensField = "max_tokens";
    };
    # merged into every request body (core/src/model-resolver.ts:303): the
    # GGUF's chat template switches (thinking on, low effort, earlier turns'
    # thinking dropped: ADR 0013) and the model card's sampling for thinking
    # (opencode sends no temperature itself). `capabilities.reasoning` lists
    # no efforts, so opencode makes no variants and sends no top-level
    # reasoning_effort that would override the kwarg (core/src/variant.ts)
    body = {
      chat_template_kwargs = {
        enable_thinking = true;
        reasoning_effort = "low";
        preserve_thinking = false;
      };
      temperature = 1.0;
      top_p = 0.95;
      top_k = 20;
      min_p = 0;
    };
  };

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
    "edit:${configHome}/opencode/*"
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
  # A `~/` rule (the portable copy's) keeps only its dot suffixes: opencode
  # 2.3 does not expand `~` in a policy (checks.opencode saw a read of
  # ~/.ssh from a project outside HOME only asked), so outside HOME the
  # portable copy relies on external_directory's ask.
  relative =
    rule:
    let
      m = builtins.match "([a-z]+):(~?)/(.*)" rule;
      action = builtins.elemAt m 0;
      parts = lib.splitString "/" (builtins.elemAt m 2);
      # the whole path only from 3 components: `etc/*` is a project folder too
      starts = lib.filter (
        k:
        (k == 0 && builtins.elemAt m 1 == "" && builtins.length parts >= 3)
        || lib.hasPrefix "." (builtins.elemAt parts k)
      ) (lib.range 0 (builtins.length parts - 1));
      suffixes = map (k: lib.concatStringsSep "/" (lib.drop k parts)) starts;
    in
    if m == null then
      [ rule ]
    else
      lib.optional (builtins.elemAt m 1 == "") rule
      ++ lib.concatMap (s: [
        "${action}:${s}"
        "${action}:*../${s}"
      ]) suffixes;
  denied = lib.unique (
    lib.concatMap relative (lib.concatMap fromClaude claudeDeny ++ reserved ++ ownConfig)
  );

  settings = {
    "$schema" = "https://opencode.ai/config.json";
    providers.qwen = {
      name = "Qwen (local llama-server)";
      package = "@opencode/ai/providers/openai-compatible";
      # opencode substitutes `{env:NAME}` when it loads the config; an unset
      # one gives "" (core/src/config/variable.ts:29), an empty baseURL, so
      # the wrapper sets a default and the portable copy has the literal URL
      settings = {
        baseURL = if portable then url else "{env:${urlVar}}";
        # a cold 65536-token prompt with partial offload takes minutes before
        # the first byte (estimate); opencode's default is 300000 ms
        # (core/src/provider.ts); between chunks it waits 900000
        headerTimeout = 1800000;
      };
      models.${modelId} = qwenModel;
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
  }
  # Playwright from nixpkgs, with its own browsers (as for Claude Code); none
  # in the portable copy (docs/opencode.md, "Local Qwen 4")
  // lib.optionalAttrs (!portable) {
    mcp.servers.playwright = {
      type = "local";
      command = [ playwright ];
    };
  };
in
{
  inherit url urlVar;
  files = {
    "opencode.json" = builtins.toJSON settings;
    # The personal rules, from the same file as Claude Code's.
    "AGENTS.md" = if portable then generated.portableRules else generated.rules;
    # grill-me is adapted from MIT-licensed text: its notice goes along
    "skills/grill-me/LICENSE" = ../claude-code/skills/grill-me/LICENSE;
  }
  // lib.mapAttrs' (name: lib.nameValuePair "agents/${name}.md") generated.agents
  // lib.mapAttrs' (name: lib.nameValuePair "skills/${name}/SKILL.md") generated.skills;
}
