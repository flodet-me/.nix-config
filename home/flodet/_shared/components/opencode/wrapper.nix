# opencode with what its config file cannot switch off set in its environment
# (read by opencode 2.3's server process; the background service it starts
# inherits it). nixpkgs' own wrapper already sets OPENCODE_DISABLE_AUTOUPDATE.
{
  lib,
  opencode,
  symlinkJoin,
  makeWrapper,
  # extra environment, e.g. the agents' git identity
  env ? { },
  # environment the user's shell may override
  defaults ? { },
}:
symlinkJoin {
  name = "opencode-${opencode.version}";
  paths = [ opencode ];
  nativeBuildInputs = [ makeWrapper ];
  postBuild = ''
    rm $out/bin/opencode
    # no models.dev catalog refresh from models.opencode.ai (the bundled snapshot stays);
    # no ~/.claude skills; no hosted free models
    makeWrapper ${opencode}/bin/opencode $out/bin/opencode \
      --set OPENCODE_DISABLE_MODELS_FETCH 1 \
      --set OPENCODE_DISABLE_CLAUDE_CODE 1 \
      --set OPENCODE_DISABLE_FREE_MODELS 1 \
      ${
        lib.concatStringsSep " " (lib.mapAttrsToList (n: v: "--set ${n} ${lib.escapeShellArg v}") env)
      } \
      ${lib.concatStringsSep " " (
        lib.mapAttrsToList (n: v: "--set-default ${n} ${lib.escapeShellArg v}") defaults
      )}
  '';
  passthru.unwrapped = opencode; # the check's positive control
  meta.mainProgram = "opencode";
}
