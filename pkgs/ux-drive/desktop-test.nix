# NixOS VM test of `ux-drive desktop` (checks.<system>.ux-drive-desktop, in
# the Gate; the Check only evaluates it): a user without a graphical session
# drives a GTK 4 window with planted faults and the same window fixed through
# desktop-test/test.sh, which also runs on a workstation.
{
  name = "ux-drive-desktop";

  nodes.machine =
    { pkgs, ... }:
    {
      virtualisation.memorySize = 2048;
      virtualisation.cores = 2;
      fonts.enableDefaultPackages = true; # text to measure
      users.users.alice = {
        isNormalUser = true;
        uid = 1000;
        linger = true; # /run/user/1000 without a login
      };
      environment.systemPackages = [
        (pkgs.callPackage ./. { })
        pkgs.procps # pgrep -g: nothing of a stopped session is left
      ];
    };

  testScript =
    { nodes, ... }:
    let
      pkgs = nodes.machine.nixpkgs.pkgs;
      apps = pkgs.callPackage ./desktop-test/apps.nix { };
    in
    ''
      machine.wait_for_unit("multi-user.target")
      machine.wait_for_unit("user@1000.service")
      print(machine.succeed(
          "su - alice -c 'export XDG_RUNTIME_DIR=/run/user/1000; "
          + "bash ${./desktop-test/test.sh} ${apps}/bin/ux-desk-bad ${apps}/bin/ux-desk-good /tmp/ux-desktop 2>&1'"
      ))
    '';
}
