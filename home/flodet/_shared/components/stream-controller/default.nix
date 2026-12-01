{
  lib,
  pkgs,
  osConfig,
  ...
}:
let
  # pactl (PipeWire's pulse server answers it) is not on the system's PATH
  toggle = pkgs.writeShellApplication {
    name = "toggle-audio-device-change";
    runtimeInputs = [
      pkgs.pulseaudio
      pkgs.gawk
      pkgs.gnugrep
    ];
    text = builtins.readFile ./scripts/toggle-audio-device-change.sh;
  };
in
{
  # Scripts for StreamController buttons, where it is installed (hosts/desktop)
  home.file.".config/stream-controller/toggle-audio-device-change.sh" =
    lib.mkIf osConfig.programs.streamcontroller.enable
      { source = lib.getExe toggle; };
}
