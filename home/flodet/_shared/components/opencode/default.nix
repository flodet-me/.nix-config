{
  config,
  lib,
  pkgs,
  ...
}:
# opencode, a second coding agent next to Claude Code, on Qwen4-35B-A3B from
# an OpenAI-compatible server outside this repository (../qwen-server.nix;
# docs/opencode.md, ADR 0009, 0013 and 0014; its rules and agents: ADR 0011). Nix owns its global config: read-only links in
# ~/.config/opencode (the directory itself stays opencode's; agents/ and
# skills/ go next to them the same way), from config.nix, which also builds
# the portable copy (../portable.nix, committed as portable/opencode). The checks.opencode flake
# check runs exactly this package and config, and the portable copy, against
# a fake server.
let
  inherit
    (import ./config.nix {
      inherit lib;
      portable = false;
      home = config.home.homeDirectory;
      configHome = config.xdg.configHome;
      playwright = lib.getExe pkgs.playwright-mcp;
    })
    files
    url
    urlVar
    ;
in
{
  home.packages = [
    (pkgs.callPackage ./wrapper.nix {
      # every opencode session (TUI, `!` commands, run, the background
      # service) commits as the agent, unsigned, as Claude Code does: its git
      # environment; a running service takes it after `opencode service restart`
      env =
        lib.filterAttrs (n: _: lib.hasPrefix "GIT_" n)
          (lib.importJSON ../claude-code/settings.json).env;
      # the server's address, unless the shell sets another (same restart)
      defaults.${urlVar} = url;
    })
  ];

  xdg.configFile = lib.mapAttrs' (
    name: file:
    lib.nameValuePair "opencode/${name}" (
      if builtins.isPath file then { source = file; } else { text = file; }
    )
  ) files;
}
