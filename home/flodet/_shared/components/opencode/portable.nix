# The portable opencode setup (packages.opencode-portable): opencode's global
# config for Linux, macOS and Windows, from the same values as home-manager's
# (config.nix), as plain files with no Nix store or home path.
# Output: $out/opencode/ (opencode.json, AGENTS.md, agents/, skills/), to copy
# into opencode's config directory, and $out/opencode.zip of that directory
# (docs/opencode.md, "opencode on any system").
{
  lib,
  runCommand,
  writeText,
  zip,
}:
let
  inherit
    (import ./config.nix {
      inherit lib;
      portable = true;
    })
    files
    ;
  source = name: file: if builtins.isPath file then file else writeText (baseNameOf name) file;
in
runCommand "opencode-portable" { nativeBuildInputs = [ zip ]; } ''
  ${lib.concatStrings (
    lib.mapAttrsToList (name: file: ''
      install -Dm644 ${source name file} "$out/opencode/${name}"
    '') files
  )}
  cd $out && zip -qrX opencode.zip opencode
''
