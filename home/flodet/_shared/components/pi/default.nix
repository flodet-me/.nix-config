{
  lib,
  pkgs,
  ...
}:
# pi (nixpkgs pi-coding-agent), a third coding agent next to Claude Code and
# opencode, on the same Qwen server (../qwen-server.nix; docs/pi.md, ADR
# 0014). Nix owns its global config: read-only links in ~/.pi/agent,
# `models.json` (the one provider and model) and `settings.json` (the
# defaults); sessions and auth.json stay pi's. pi has no permission system:
# it runs every command the model decides on (docs/pi.md, Safety).
# checks.pi runs exactly this package and config against a fake server.
let
  qwen = import ../qwen-server.nix;

  # shortcut: the address is written in (pi 1.6's baseUrl takes no
  # environment variable, tried; opencode reads QWEN_BASE_URL), so another
  # one is a change in qwen-server.nix; upgrade when pi reads it from the
  # environment.
  models.providers.qwen = {
    name = "Qwen";
    baseUrl = qwen.url;
    api = "openai-completions";
    # no key; pi lists a provider only when it has one
    apiKey = "none";
    compat = {
      # the chat template's own switches, as opencode sends them (ADR 0013):
      # thinking on or off, the effort pi's level maps to, earlier turns'
      # thinking dropped; no top-level reasoning_effort
      thinkingFormat = "chat-template";
      chatTemplateKwargs = {
        enable_thinking."$var" = "thinking.enabled";
        reasoning_effort."$var" = "thinking.effort";
        preserve_thinking = false;
      };
      maxTokensField = "max_tokens";
    };
    models = [
      {
        id = qwen.modelId;
        inherit (qwen) name;
        reasoning = true;
        input = [ "text" ];
        contextWindow = qwen.context;
        maxTokens = qwen.output;
        # Qwen4's template takes xhigh, high, low and off and raises an error
        # on anything else: null levels are clamped by pi to a neighbour
        thinkingLevelMap = {
          off = "off";
          minimal = null;
          low = "low";
          medium = null;
          high = "high";
          xhigh = "xhigh";
          max = null;
        };
        samplingParams = qwen.sampling;
      }
    ];
  };

  settings = {
    defaultProvider = "qwen";
    defaultModel = qwen.modelId;
    defaultThinkingLevel = "low";
    enabledModels = [ "qwen/*" ];
  };

  pi = pkgs.symlinkJoin {
    name = "pi-${pkgs.pi-coding-agent.version}";
    paths = [ pkgs.pi-coding-agent ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    # no model catalog refresh or other startup network traffic, no install
    # telemetry; it commits as the agent, unsigned, as Claude Code does
    postBuild = ''
      rm $out/bin/pi
      makeWrapper ${lib.getExe pkgs.pi-coding-agent} $out/bin/pi \
        --set PI_OFFLINE 1 \
        --set PI_TELEMETRY 0 \
        ${lib.concatStringsSep " " (
          lib.mapAttrsToList (n: v: "--set ${n} ${lib.escapeShellArg v}") (
            lib.filterAttrs (n: _: lib.hasPrefix "GIT_" n) (lib.importJSON ../claude-code/settings.json).env
          )
        )}
    '';
    meta.mainProgram = "pi";
  };
in
{
  home.packages = [ pi ];
  home.file.".pi/agent/models.json".text = builtins.toJSON models;
  home.file.".pi/agent/settings.json".text = builtins.toJSON settings;
}
