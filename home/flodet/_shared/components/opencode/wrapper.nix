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
  # variables opencode needs set (the hosted provider's key): without one,
  # every command but help, version, `service stop|status` fails naming it,
  # as opencode itself would just send no key
  requireEnv ? [ ],
}:
let
  require =
    n:
    "case \"\$*\" in -h | --help | -v | --version | 'service stop' | 'service status') ;; *) if [ -z \"\$${n}\" ]; then echo 'opencode: ${n} is not set: export your token first (docs/opencode.md, Hosted Qwen)' >&2; exit 1; fi ;; esac";
in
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
      ${lib.concatMapStringsSep " " (n: "--run ${lib.escapeShellArg (require n)}") requireEnv}
  '';
  passthru.unwrapped = opencode; # the check's positive control
  meta.mainProgram = "opencode";
}
