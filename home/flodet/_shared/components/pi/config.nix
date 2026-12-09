# pi's global config files, for home-manager (default.nix) and the portable
# copy (../portable.nix, committed as portable/pi): the one provider and model
# on the Qwen server (../qwen-server.nix) and the defaults (docs/pi.md).
# Not a module; imported with `import`.
# Output: { "models.json" = attrs; "settings.json" = attrs; }, each file's
# content, relative to pi's agent directory (~/.pi/agent).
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
in
{
  "models.json" = models;
  "settings.json" = settings;
}
