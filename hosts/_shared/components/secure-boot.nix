# Secure Boot with Limine and sbctl, in place of systemd-boot (uefi-boot.nix).
# The signed Limine binary carries the hash of its config, and the config the
# hashes of every kernel and initrd, so nothing unsigned boots once Secure
# Boot is on. The keys live in /var/lib/sbctl (persisted, impermanence) and
# are enrolled in the firmware by hand: docs/secure-boot.md, ADR 0016.
# The LUKS passphrase is still typed at boot: the TPM does not unlock the disk.
{ lib, pkgs, ... }:
{
  boot.loader = {
    systemd-boot.enable = lib.mkForce false;
    # Limine at timeout 0 never shows its menu, so older generations could not
    # be picked; quiet hides the 1 s countdown, a key press during it opens it.
    timeout = lib.mkForce 1;
    limine = {
      enable = true;
      efiSupport = true;
      maxGenerations = 10;
      extraConfig = "quiet: yes";
      secureBoot = {
        enable = true;
        # Also on a fresh install, where /var/lib/sbctl is empty; nothing is
        # enrolled automatically (docs/secure-boot.md).
        autoGenerateKeys = true;
      };
      # The bootloader is installed before activation mounts /var/lib/sbctl
      # from /persist: keys made then are gone after the next reboot.
      extraInstallCommands = ''
        if ! ${pkgs.util-linux}/bin/mountpoint -q /var/lib/sbctl; then
          echo "secure-boot: /var/lib/sbctl is not the persisted one yet; reboot and switch again before enrolling keys (docs/secure-boot.md)" >&2
        fi
      '';
    };
  };
  environment.systemPackages = [ pkgs.sbctl ];
}
