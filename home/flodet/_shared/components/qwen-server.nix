# The Qwen server both coding agents talk to, opencode (./opencode) and pi
# (./pi): one set of facts, each client writes them in its own config format.
# Not a module; imported with `import`. The server itself is not part of this
# repository (docs/opencode.md, "The Qwen server"; ADR 0014).
# Output: { url; modelId; name; context; output; sampling; }.
{
  # OpenAI-compatible base URL (opencode: the default of QWEN_BASE_URL)
  url = "http://127.0.0.1:8080/v1";
  # the id the server answers in /v1/models
  modelId = "qwen4-35b-a3b";
  name = "Qwen4 35B-A3B";
  # Assumed, not sourced: the context the server runs (it must run at least
  # this); far below the model's 1M. opencode 2.3 compacts at
  # context - max(15%, 16000) tokens (read from its bundled code, not tried)
  # and asks each step for at most `output` tokens, less when the context has
  # less room (session/model-request.ts, outputLimit). Reasoning counts
  # against `output`: a write-up saw 8192 used up by thinking alone, so 32768.
  # checks.opencode keeps the generated rules, largest agent and factory
  # skill within a fifth of it (docs/opencode.md; ADR 0011).
  context = 65536;
  output = 32768;
  # the model card's sampling for thinking, sent with every request
  sampling = {
    temperature = 1.0;
    top_p = 0.95;
    top_k = 20;
    min_p = 0;
  };
}
