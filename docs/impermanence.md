# Impermanence

All hosts (`desktop`, `laptop`, `moon`, `vps`) wipe their root filesystem on
every boot. The workstations are LUKS-encrypted, the servers are not. Only
these survive:

| Path       | What                                                                                        |
| ---------- | ------------------------------------------------------------------------------------------- |
| `/nix`     | The store. Cleaned by `nh clean` (weekly, keeps 5 generations and 30 days), not by reboots. |
| `/home`    | Kept entirely: projects, dotfiles, caches.                                                  |
| `/persist` | System state listed in `environment.persistence."/persist"` (on servers all of `/var/lib`). |
| `/boot`    | ESP.                                                                                        |

Everything else (stray files in `/etc` and `/var`, `/tmp`, `/root`, state from
services that isn't declared) is gone after a reboot.

Config: `hosts/_shared/components/impermanence/` (`disko.nix` = disk layout,
`default.nix` = rollback + persist list, `rollback.sh` = what the initrd runs,
tested on a btrfs image by `checks.x86_64-linux.impermanence-rollback`, a VM
test that needs KVM).

Why: [ADR 0002](adr/0002-impermanence.md).

## Day to day

- `fs-diff` lists every file currently on the ephemeral root, i.e. what the
  next reboot deletes. Run it after setting up something new.
- To keep a path, add it to `directories`/`files` in
  `impermanence/default.nix`, rebuild, and copy the current contents into
  `/persist/<path>` **before** rebooting.
- Forgot something? The previous roots are kept for
  `impermanence.oldRootRetentionDays` (7) days. That includes `/tmp` and
  `/root`, so a big temporary file (a VM image, a build) stays on disk for
  that long after a reboot; delete it before rebooting.
  ```sh
  sudo mount -o subvol=/ /dev/mapper/crypted /mnt
  ls /mnt/old_roots/
  ```

## Snapshots and scrub

- btrbk snapshots `/home` hourly into `/.snapshots` (kept: all for 2 days, then
  48 hourly, 14 daily, 4 weekly). Restore by copying out of
  `/.snapshots/home.<timestamp>/`. These are not backups: same disk. To also
  send them to another disk or machine (btrfs send/receive, incremental), set
  `impermanence.sendSnapshotsTo = "/run/media/.../backup";` or
  `"ssh://moon/mnt/backup/laptop";` in the host (off by default; the target
  needs btrfs and, for ssh, a btrbk-capable key).
- Deleted files in `/home` only free space once the last snapshot holding them
  expires (up to ~4 weeks).
- `btrfs scrub` runs monthly (`btrfs-scrub@-.timer`); check results with
  `sudo btrfs scrub status /`.

## Upkeep on the workstations

`hosts/_shared/components/workstation-health.nix`:

- zram swap next to the swap file, with the ArchWiki zram sysctls
  (`vm.swappiness=180`, `page-cluster=0`, watermark tuning), and `earlyoom`,
  which kills the runaway process (with a notification) once zram is full,
  before the disk swap file thrashes (`freeSwapThreshold` 68%, assumes a swap
  file about the RAM size). It prefers compilers, linkers, java, node and
  dotnet and avoids gnome-shell and Xwayland. `systemd-oomd` is off so there is
  only one OOM killer.
- The Nix daemon builds with `SCHED_BATCH` (`components/workstation.nix`), so
  the desktop stays responsive during builds.
- `smartd` watches the disks and warns by desktop notification.
- The journal is capped at 500 MB / 3 months and coredumps at 1 GB.
- `systemd.sleep` hibernate delay (2 h): hibernate to the btrfs swap file works
  without a `resume_offset` kernel parameter, because systemd records the
  swap file's location in an EFI variable and the initrd reads it back. Try
  `systemctl hibernate` on the real machine before relying on it. The desktop
  should not hibernate: its NVIDIA driver does not save the GPU memory
  (`powerManagement.enable = false`).
- Nix collects garbage by itself when less than 5 GB are free during a build
  (`min-free`/`max-free` in `components/nix.nix`).

## Testing in a VM

```sh
nix run .#nixosConfigurations.laptop.config.system.build.vmWithDisko
```

Works for every impermanent host (desktop, laptop, servers). LUKS passphrase is
`disko`, user `flodet` with the config's password. Disk size (room for swap),
memory and the desktop's nvidia assertion are preset for this VM. Secrets are
missing in it (the VM's key isn't registered), which is expected.

## Migrating a host (reinstall, wipes the disk)

Easiest: the installer stick (`docs/installer.md`), which automates the steps
below and is the only way for `desktop`: its data disk is formatted with a key
file that only `install-host` creates and stores (`components/data-disk.nix`).
Switching an existing ext4 install to this config does **not** work. Do not
run `nixos-rebuild switch` on a host that hasn't been reinstalled.

1. Back up `/home/flodet` (including `~/.gnupg`) and, if wanted,
   `/etc/NetworkManager/system-connections`,
   `/var/lib/libvirt` (Docker is rootless: `~/.cache/docker`, not in the `/home` snapshots).
2. Boot a NixOS installer, get this repo onto it, check the target disk with
   `lsblk` (it must match `device` in the host's `default.nix`).
3. Partition, format and mount (asks for the new LUKS passphrase):
   ```sh
   sudo nix --experimental-features "nix-command flakes" run \
     github:nix-community/disko/latest -- --mode destroy,format,mount --flake .#<HOST>
   ```
4. Restore data:
   ```sh
   sudo rsync -aHAX <backup>/home/ /mnt/home/
   sudo mkdir -p /mnt/persist/etc/NetworkManager
   sudo rsync -a <backup>/system-connections /mnt/persist/etc/NetworkManager/
   ```
5. Create the host's sops key and register it (needs the YubiKey on some
   machine; details in `docs/secrets.md`):
   ```sh
   sudo mkdir -p /mnt/persist/var/lib/sops-nix
   sudo nix --extra-experimental-features "nix-command flakes" shell nixpkgs#age \
     -c age-keygen -o /mnt/persist/var/lib/sops-nix/key.txt   # prints the public key
   # sops-register-host <host> <pubkey> (docs/secrets.md); install-host does all of this
   ```
   Skipping this still boots, but secrets (e.g. Mullvad login) stay missing
   until the key is registered and you switch again.
6. Install and reboot. This needs a network: `--flake` evaluates against the
   still empty `/mnt` store and fetches the flake inputs. Offline, use the
   installer stick (`install-host` builds in the stick's store first):
   ```sh
   sudo nixos-install --flake .#<HOST> --no-root-passwd
   ```
