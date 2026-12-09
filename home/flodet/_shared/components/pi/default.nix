{
  lib,
  pkgs,
  ...
}:
# pi (nixpkgs pi-coding-agent), a third coding agent next to Claude Code and
# opencode, on the same Qwen server (../qwen-server.nix; docs/pi.md, ADR
# 0014). Nix owns its global config: read-only links in ~/.pi/agent,
# `models.json` (the one provider and model) and `settings.json` (the
# defaults), from config.nix, which also gives the portable copy
# (portable/pi); sessions and auth.json stay pi's. pi has no permission system:
# it runs every command the model decides on (docs/pi.md, Safety).
# checks.pi runs exactly this package and config against a fake server.
let
  pi = pkgs.symlinkJoin {
    name = "pi-${pkgs.pi-coding-agent.version}";
    paths = [ pkgs.pi-coding-agent ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    # no model catalog refresh or other startup network traffic; it commits
    # as the agent, unsigned, as Claude Code does
    postBuild = ''
      rm $out/bin/pi
      makeWrapper ${lib.getExe pkgs.pi-coding-agent} $out/bin/pi \
        --set PI_OFFLINE 1 \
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
  home.file = lib.mapAttrs' (
    name: value: lib.nameValuePair ".pi/agent/${name}" { text = builtins.toJSON value; }
  ) (import ./config.nix);
}
