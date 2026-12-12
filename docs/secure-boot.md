# Secure Boot (laptop)

The laptop boots Limine, signed with your own keys. With Secure Boot on, the
firmware starts only that signed Limine, and Limine starts only the kernels
and initrds it has hashes for: nobody can swap the code that asks for your
disk passphrase. You still type the passphrase at every boot; the TPM does
not unlock the disk.

Do this once after installing the laptop (docs/installer.md) or after the
first `update` that brought Limine. About 15 minutes.

## Turn it on

1. **Reboot once** into the new system, so the key folder
   `/var/lib/sbctl` is the one kept across reboots. Limine starts (a key
   press in the first second shows its menu), then the passphrase prompt.
2. **Switch again**, which makes the keys and signs Limine with them:
   ```sh
   sudo /run/current-system/bin/switch-to-configuration boot
   sudo ls /persist/var/lib/sbctl/keys    # must show: db  KEK  PK
   sudo sbctl verify                      # must show limine's BOOTX64.EFI as signed;
                                          # kernels "not signed" is right (Limine checks their hash)
   ```
   If it prints `secure-boot: /var/lib/sbctl is not the persisted one yet`,
   you skipped step 1: reboot and repeat this step. Never enroll keys after
   that warning.
3. **Firmware setup:** reboot, press **F1**. Security → Secure Boot →
   **Reset to Setup Mode** (not "Clear All Secure Boot Keys"). Under
   Security → Password, set a **Supervisor Password** and keep it safe:
   without it anyone can just turn Secure Boot off. Save and boot Linux.
4. **Enroll the keys**, keeping Microsoft's (the firmware of the graphics and
   Thunderbolt chips needs them). The kernel marks the firmware's key
   variables immutable and sbctl refuses to write them ("File is
   immutable"), so lift that flag first (it comes back at the next boot):
   ```sh
   sudo $(nix build --no-link --print-out-paths nixpkgs#e2fsprogs.bin)/bin/chattr -i \
     /sys/firmware/efi/efivars/KEK-* /sys/firmware/efi/efivars/db-*
   sudo sbctl enroll-keys --microsoft
   ```
5. **Turn it on:** reboot, F1, Security → Secure Boot → **On**. Save, boot,
   then check:
   ```sh
   sbctl status     # Secure Boot: ✓ Enabled, Setup Mode: ✓ Disabled
   ```
6. **Optional cleanup** once step 5 works, only if Limine came by an
   `update` (not after an install from the stick): the old boot loader is
   still on the boot partition (it was the way back until now):
   ```sh
   sudo bootctl remove && sudo rm -r /boot/EFI/nixos /boot/loader
   ```

From now on nothing changes for you: `update` signs every new generation.

## If something goes wrong

The way out is always the same: F1 → Security → Secure Boot → **Off** (needs
the supervisor password). The laptop then boots as before; fix the cause and
turn it on again.

| You see                                                             | Probable cause                                        | What to do                                                                                                     |
| ------------------------------------------------------------------- | ----------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| After the first `update`, the firmware or no boot loader            | the new Limine entry is not first or did not start    | F12, pick "Limine"; if that fails, "Linux Boot Manager" (the old loader, until step 6)                         |
| Step 2: `ls` says no such file, or the warning appears              | no reboot since Limine came in (step 1 skipped)       | reboot, repeat step 2                                                                                          |
| Step 4: `sbctl` says the firmware is not in Setup Mode              | step 3 not saved, or the wrong menu item              | repeat step 3                                                                                                  |
| Step 4: `File is immutable: /sys/firmware/efi/efivars/...`          | the `chattr -i` line of step 4 was skipped            | run the `chattr -i` line, then `enroll-keys` again                                                             |
| After step 5 or a later `update`: "Security Violation" / red screen | Limine is signed with keys the firmware does not know | Secure Boot off, boot, `sudo sbctl verify`; are the keys in `/persist/var/lib/sbctl/keys`? Then step 2 and 3-5 |
| A Limine panic about a hash or checksum                             | a file on the boot partition changed or is damaged    | Secure Boot off does not help here: pick an older generation in the menu (next row), then `update`             |
| A new generation does not work                                      | a normal config problem, not Secure Boot              | at boot press a key in the first second, pick an older generation (Limine keeps 10)                            |
| Keys deleted or laptop reinstalled                                  | new keys, the firmware still trusts the old ones      | Secure Boot off, then this whole page again from step 1                                                        |

## How it works

- Config: `hosts/_shared/components/secure-boot.nix`, decision in
  [ADR 0016](adr/0016-limine-secure-boot.md). Limine's config hash is
  enrolled in the signed Limine binary, and the config holds the hashes of
  every kernel and initrd, so the chain needs no other signatures.
- Keys: made by the boot loader install (`autoGenerateKeys`) when none exist,
  kept in `/persist/var/lib/sbctl`. The install runs before `/var/lib/sbctl`
  is mounted from `/persist` on the first switch to this config, so those
  first keys are lost at the next reboot: hence step 1. If the keys are ever
  lost, the next switch makes new ones without asking, and the laptop then
  boots only with Secure Boot off until they are enrolled.
- Boot menu: Limine at timeout 0 never shows its menu, so the laptop waits 1
  second, hidden (`quiet`); a key press shows it.
- The TPM 2.0 only receives measurements (Limine turns that on under Secure
  Boot); nothing is sealed to it.
- A reinstall from the stick needs Secure Boot off and makes new keys. An
  install with Limine has not been tested end to end yet (docs/testing.md,
  "Test the installer end to end").
