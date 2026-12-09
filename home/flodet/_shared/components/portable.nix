# The portable agent configs (packages.portable-tree): opencode's and pi's global
# config for Linux, macOS and Windows, from the same values as home-manager's
# (opencode/config.nix, pi/config.nix), as plain files with no Nix store or
# home path. `nix run .#portable` writes them into the repository's
# portable/ (portable/README.md: where each goes), checks.portable fails
# when that copy differs.
# Output: $out/opencode/ (opencode.json, AGENTS.md, agents/, skills/), for
# opencode's config directory; $out/pi/ (models.json, settings.json), for
# pi's agent directory; $out/VERSIONS, the opencode and pi versions the
# flake checks run these files with. JSON indented by jq, for reading and
# editing by hand.
{
  lib,
  runCommand,
  writeText,
  jq,
  opencode,
  pi-coding-agent,
}:
let
  opencodeFiles =
    (import ./opencode/config.nix {
      inherit lib;
      portable = true;
    }).files;
  piFiles = lib.mapAttrs (_: builtins.toJSON) (import ./pi/config.nix);
  source = name: file: if builtins.isPath file then file else writeText (baseNameOf name) file;
  install =
    dir: files:
    lib.concatStrings (
      lib.mapAttrsToList (name: file: ''
        mkdir -p "$(dirname "$out/${dir}/${name}")"
        ${
          if lib.hasSuffix ".json" name then "jq . ${source name file} >" else "cp ${source name file}"
        } "$out/${dir}/${name}"
      '') files
    );
in
runCommand "portable" { nativeBuildInputs = [ jq ]; } ''
  ${install "opencode" opencodeFiles}
  ${install "pi" piFiles}
  printf 'opencode %s\npi %s\n' ${opencode.version} ${pi-coding-agent.version} >$out/VERSIONS
''
