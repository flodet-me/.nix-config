# Secure Boot (laptop)

The laptop boots with Limine instead of systemd-boot, signed with its own
keys (`hosts/_shared/components/secure-boot.nix`, [ADR 0016](adr/0016-limine-secure-boot.md)).
Once the keys are enrolled and Secure Boot is on, the firmware only starts
the signed Limine binary; Limine checks its config against the hash enrolled
in that binary, and every kernel and initrd against the hash in the config.
A changed initrd (the code that asks for the LUKS passphrase) no longer boots.

The disk passphrase is still typed at every boot. The laptop's TPM 2.0 is not
used to unlock the disk; Limine only measures the boot into it (forced on
under Secure Boot).

What stays on you:

- **BIOS supervisor password.** Without it anyone at the keyboard turns
  Secure Boot off in the firmware setup and boots what they like.
- **Keys.** `/var/lib/sbctl` (persisted in `/persist/var/lib/sbctl`) holds
  the private signing keys. A reinstall makes new ones: enroll them again.

## Turning it on (once, after the switch to this config)

The switch that installs Limine runs before `/var/lib/sbctl` is mounted from
`/persist`, so the keys it makes are lost at the next reboot (it warns
`secure-boot: /var/lib/sbctl is not the persisted one yet`). Enroll only the
keys of the second switch:

1. `update`, reboot. Limine boots (press a key during the first second for
   its menu), the passphrase prompt comes as before.
2. `sudo /run/current-system/bin/switch-to-configuration boot`: installs the
   bootloader again, which makes the keys in the persisted directory and
   signs Limine with them; no warning this time. Check:
   ```sh
   sudo ls /persist/var/lib/sbctl/keys   # db  KEK  PK
   sudo sbctl verify                     # the limine BOOTX64.EFI: signed
   ```
3. Reboot into the firmware setup (F1): Security → Secure Boot →
   "Reset to Setup Mode" (not "Clear All Secure Boot Keys": that also drops
   the list of revoked binaries). Set a supervisor password if there is none.
4. Boot Linux and enroll, keeping Microsoft's keys (the firmware and option
   ROMs of the graphics and Thunderbolt chips are signed with them):
   ```sh
   sudo sbctl enroll-keys --microsoft
   ```
5. Reboot into the firmware setup, Secure Boot → On. Boot, then
   `sbctl status` shows `Secure Boot: ✓ Enabled` and Setup Mode disabled.

Old systemd-boot files stay on the ESP and its boot entry in the firmware;
they are the way back while Limine is new (see below) and no longer boot
with Secure Boot on. Once step 5 works, remove them:
`sudo bootctl remove` (systemd-boot and its firmware entry), then
`sudo rm -r /boot/EFI/nixos /boot/loader` (its kernels and entries; Limine
keeps its own in `/boot/limine` and `/boot/EFI/limine`).

## When something goes wrong

- **Limine does not start after step 1:** F12 at power-on, pick "Linux Boot
  Manager" (systemd-boot, still there with its generations), Secure Boot off.
- **Laptop does not boot after a switch** ("Security Violation" from the
  firmware, or a Limine panic about a hash): turn Secure Boot off in the
  firmware setup, boot, find the cause (`sudo sbctl verify`, are the keys
  still in `/persist/var/lib/sbctl/keys`?), switch, turn it on again.
- **An older generation:** press a key during the first second of boot for
  Limine's menu (up to 10 generations).
- **Reinstall:** the stick needs Secure Boot off anyway (docs/installer.md);
  afterwards follow "Turning it on" from step 2. The install makes keys in
  the chroot that are lost like those of step 1; an install with Limine has
  not been tested end to end yet (docs/testing.md, "Test the installer end to
  end").
