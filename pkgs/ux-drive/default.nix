# `ux-drive`: drives a UI without a window for the `ux-reviewer` agent
# (home/flodet/_shared/components/claude-code/agents/ux-reviewer.md).
# Kinds: `term` (a TUI or CLI in tmux) and `desktop` (a Linux desktop app in
# a headless cage). Tests: ./test.nix (checks.<system>.scripts) and
# ./desktop-test.nix (a NixOS VM, checks.<system>.ux-drive-desktop).
{
  lib,
  writeShellApplication,
  writeText,
  at-spi2-core,
  cage,
  coreutils,
  dbus,
  glib,
  gobject-introspection,
  gnugrep,
  grim,
  python3,
  tmux,
  util-linux,
  wlr-randr,
  wtype,
}:
let
  python = python3.withPackages (ps: [
    ps.pyatspi
    ps.pygobject3
  ]);
  # the app's session bus: nothing to activate (no portals, gvfs, dconf, systemd)
  sessionConf = writeText "ux-drive-session.conf" ''
    <!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN"
     "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
    <busconfig>
      <type>session</type>
      <listen>unix:tmpdir=/tmp</listen>
      <auth>EXTERNAL</auth>
      <policy context="default">
        <allow send_destination="*" eavesdrop="true"/>
        <allow eavesdrop="true"/>
        <allow own="*"/>
      </policy>
    </busconfig>
  '';
in
writeShellApplication {
  name = "ux-drive";
  # only what `term` needs and what may sit on the app's PATH; desktop's
  # tools are called by store path below
  runtimeInputs = [
    coreutils
    tmux
    gnugrep
    util-linux # script: `term run --tty`; setsid: `desktop start`
  ];
  text = ''
    cage=${lib.getExe cage}
    grim=${lib.getExe grim}
    wtype=${lib.getExe wtype}
    wlr_randr=${lib.getExe wlr-randr}
    dbus_daemon=${dbus}/bin/dbus-daemon
    session_conf=${sessionConf}
    a11y_conf=${at-spi2-core}/share/defaults/at-spi2/accessibility.conf
    registryd=${at-spi2-core}/libexec/at-spi2-registryd
    python=${python.interpreter}
    typelibs=${at-spi2-core}/lib/girepository-1.0:${glib.out}/lib/girepository-1.0:${gobject-introspection}/lib/girepository-1.0
    a11y_py=${./a11y.py}
  ''
  + builtins.readFile ./ux-drive.sh;
}
