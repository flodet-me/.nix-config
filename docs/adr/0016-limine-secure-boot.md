# 0016: Secure Boot on the laptop with Limine and sbctl

Date: 2026-12-12. Status: accepted, implemented ([secure-boot.md](../secure-boot.md)).
Decided by: agent (the user asked for Secure Boot on the laptop and to keep
typing the LUKS passphrase).

## Context

The laptop's disk is LUKS-encrypted, but its ESP is not: anyone with the
laptop for a few minutes can replace the initrd with one that records the
passphrase. Secure Boot with the user's own keys stops that. The laptop (a
ThinkPad T480) has UEFI and a TPM 2.0; desktop and moon stay on systemd-boot.

## Options

1. **lanzaboote** (separate flake input, signed unified kernel images on
   systemd-boot). GPL-3.0; its README calls it still in development with
   sharp edges.
2. **Limine** with `boot.loader.limine.secureBoot` from nixpkgs. Limine is
   under permissive licenses only (nixpkgs: 0BSD, BSD-2/3-Clause,
   BSD-2-Clause-Patent, BSD-Source-Code, MIT), sbctl MIT; no new flake input; the module has a VM test in
   nixpkgs (`nixosTests.limine.secureBoot`). The signed binary carries the
   hash of its config and the config the hashes of kernels and initrds
   (Limine's USAGE.md, "Secure Boot").
3. **TPM unlock** (`systemd-cryptenroll --tpm2-pcrs=7`) in addition: rejected
   by the user, the passphrase stays.

## Decision

Option 2, in its own module imported only by the laptop. Keys are generated
by the bootloader install (`autoGenerateKeys`, so a fresh install does not
stop for missing keys; not yet tested end to end) and enrolled by hand; `/var/lib/sbctl` is persisted. The boot menu timeout is 1 s
with `quiet: yes`, because Limine at timeout 0 cannot show its menu.

## Consequences

- A switch on the laptop re-signs Limine with the keys in `/var/lib/sbctl`;
  if they are lost, new ones are made silently and the laptop only boots
  again with Secure Boot off (docs/secure-boot.md).
- The first switch to Limine makes keys that are lost at the next reboot;
  keys are enrolled only after a second switch.
- Reinstalling means enrolling new keys again.
- A BIOS supervisor password is required for this to protect anything.
