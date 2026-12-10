{ pkgs, ... }:

{

  environment.systemPackages = with pkgs; [
    cudaPackages.cudatoolkit
  ];

  hardware.nvidia-container-toolkit.enable = true;
  # Like nvidia-persistenced (nvidia-graphics-driver.nix): after a driver update
  # it fails against the still-loaded old module and fails the switch.
  systemd.services.nvidia-container-toolkit-cdi-generator.restartIfChanged = false;
}
