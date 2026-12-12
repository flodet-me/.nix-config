# Impermanence

All hosts (`desktop`, `laptop`, `moon`, `vps`) wipe their root filesystem on
every boot. Only declared state survives. You need this page when you set up
something that must survive a reboot, or when something is gone after one.

| Path       | What survives                                                                               |
| ---------- | ------------------------------------------------------------------------------------------- |
| `/nix`     | The store. Cleaned by `nh clean` (weekly, keeps 5 generations and 30 days), not by reboots. |
| `/home`    | Kept entirely: projects, dotfiles, caches.                                                  |
| `/persist` | System state listed in `environment.persistence."/persist"` (on servers all of `/var/lib`). |
| `/boot`    | The EFI system partition.                                                                   |

Everything else is gone after a reboot: stray files in `/etc` and `/var`,
`/tmp`, `/root`, and state of services that is not declared. The
workstations are LUKS-encrypted, the servers are not.

Why: [ADR 0002](adr/0002-impermanence.md).

## Find what a reboot would delete

```sh
fs-diff            # on a server: ssh <name> fs-diff
```

It lists every file on the wiped root, except `/tmp`, `/var/tmp`, NixOS's
own `/etc` links and `/etc/machine-id`. Run it after setting up something
new.

## Keep a new path

Servers already keep all of `/var/lib`; this is mostly for the workstations.

1. Add the path to `directories` or `files` in
   `hosts/_shared/components/impermanence/default.nix` (next to the
   others, under the condition that the service is enabled). A module can
   also add its own, as `server/backup.nix` does:
   ```nix
   environment.persistence."/persist".directories = [ "/var/lib/foo" ];
   ```
2. Before rebuilding, put the current contents into `/persist`:
   ```sh
   sudo mkdir -p /persist/var/lib
   sudo cp -aT /var/lib/foo /persist/var/lib/foo    # a directory
   sudo mv /etc/foo.conf /persist/etc/foo.conf      # a file: move it
   ```
3. Rebuild (`update`; a server: deploy, docs/cloud.md).
4. Check: `findmnt /var/lib/foo` shows `[/persist/var/lib/foo]` in its
   source. If it shows nothing yet, the mount comes at the next boot: copy again (step 2)
   just before rebooting. After the reboot `fs-diff` no longer lists it.

## Get something back from an old root

The wiped roots are kept for 7 days (`impermanence.oldRootRetentionDays`),
counted from the reboot that replaced them.

```sh
sudo mount -o subvol=/ "$(findmnt -nvo SOURCE /)" /mnt
ls /mnt/old_roots/                          # one per boot: <date>_<time>-<number>
sudo cp -a /mnt/old_roots/<root>/etc/foo.conf /persist/etc/
sudo umount /mnt
```

This includes `/tmp` and `/root`, so a big temporary file (a VM image, a
build) stays on disk for 7 days after a reboot: delete it before rebooting.

## Get a file back from a /home snapshot

btrbk snapshots `/home` every hour. Copy the file out of
`/.snapshots/home.<timestamp>/`. These snapshots are on the same disk: they
are not backups.

## If something goes wrong

| You see                                                  | Probable cause                                                                          | What to do                                                     |
| -------------------------------------------------------- | --------------------------------------------------------------------------------------- | -------------------------------------------------------------- |
| After a reboot a setting, login or service state is gone | its path is not kept                                                                    | get it back from an old root, then "Keep a new path"           |
| The switch reports `A file already exists at <path>!`    | a newly kept file still exists on the root                                              | move it into `/persist` ("Keep a new path", step 2), rebuild   |
| `ls /mnt/old_roots/` has no root of the day you need     | older than 7 days                                                                       | gone; only `/home` snapshots or backups                        |
| Deleting files does not free space                       | `/home` snapshots hold them (about 4 weeks); old roots hold `/tmp` and `/root` (7 days) | wait; delete big files in an old root (above)                  |
| Boot log: `could not delete /btrfs_tmp/old_roots/...`    | an old root could not be removed                                                        | only a warning; the next boot tries again                      |
| `btrbk-home` fails with `sendSnapshotsTo` set            | the target is not mounted or reachable                                                  | connect it; it fails (and logs) until the target is back       |
| `sudo btrfs scrub status /` reports errors               | damaged data on the disk                                                                | check the disk (`smartd` warnings), copy important data off it |

## How it works

### Config

`hosts/_shared/components/impermanence/`:

- `disko.nix`: the disk layout (btrfs, inside LUKS on `desktop` and
  `laptop`). `cacheSubvolume = true` (desktop, laptop) puts `~/.cache` on
  its own subvolume, outside the `/home` snapshots.
- `default.nix`: the boot rollback, the persist list, btrbk, scrub and
  `fs-diff`.
- `rollback.sh`: what the initrd runs. It moves the root subvolume to
  `old_roots/<its mtime>-<pid>`, creates an empty root, and deletes old roots
  older than the retention (with the subvolumes inside them). Tested on a
  btrfs image by `checks.x86_64-linux.impermanence-rollback`, a VM test that
  needs KVM.
- `names.nix`: names the disk layout, the rollback and the installer share.

### What `/persist` keeps

The list is in `default.nix`: on the workstations a curated one (each entry
only when its service is on, e.g. NetworkManager's connections, bluetooth,
the Secure Boot keys, libvirt), plus the file `/etc/machine-id`. Servers set
`impermanence.persistVarLib`: all of `/var/lib` instead of its entries.

Two things are read straight from `/persist`, not through bind mounts: the
sops key (`/persist/var/lib/sops-nix/key.txt`, docs/secrets.md), because
secrets are decrypted during activation, before the bind mounts exist; and
the SSH host key (`/persist/etc/ssh/ssh_host_ed25519_key`, ed25519 only).
`/persist` and `/home` are mounted in the initrd (`neededForBoot`): users
are created during activation.

The bind mounts come from the impermanence module (nix-community). A kept
file is bind-mounted (or linked) at activation, and activation refuses a
file that already exists on the root. A kept directory gets a systemd mount
unit.

### Snapshots and scrub

- btrbk snapshots `/home` hourly into `/.snapshots`, kept: all for 2 days,
  then 48 hourly, 14 daily, 4 weekly.
- To also send them to another disk or machine (btrfs send/receive,
  incremental), set `impermanence.sendSnapshotsTo = "/run/media/.../backup";`
  or `"ssh://moon/mnt/backup/laptop";` in the host. Off by default; the
  target needs btrfs and, for ssh, a btrbk-capable key.
- Deleted files in `/home` only free space once the last snapshot holding
  them expires (up to about 4 weeks).
- `btrfs scrub` runs monthly (`btrfs-scrub@-.timer`); results:
  `sudo btrfs scrub status /`.
- Not in the `/home` snapshots: `~/.cache` (its own subvolume) and, on the
  desktop, `~/Projects` and `~/Games` (bind mounts from the data disk,
  docs/installer.md).

### Upkeep on the workstations

`hosts/_shared/components/workstation-health.nix`:

- zram swap next to the swap file, with the ArchWiki zram sysctls
  (`vm.swappiness=180`, `page-cluster=0`, watermark tuning), and `earlyoom`,
  which kills the runaway process (with a notification) once zram is full,
  before the disk swap file thrashes (`freeSwapThreshold` 68%, assumes a
  swap file about the RAM size). It prefers compilers, linkers, java, node
  and dotnet and avoids gnome-shell and Xwayland. `systemd-oomd` is off so
  there is only one OOM killer.
- The Nix daemon builds with `SCHED_BATCH` (`components/workstation.nix`),
  so the desktop stays responsive during builds.
- `smartd` watches the disks and warns by desktop notification.
- The journal is capped at 500 MB / 3 months and coredumps at 1 GB.
- `systemd.sleep` hibernate delay (2 h): hibernate to the btrfs swap file
  works without a `resume_offset` kernel parameter, because systemd records
  the swap file's location in an EFI variable and the initrd reads it back.
  Try `systemctl hibernate` on the real machine before relying on it. The
  desktop should not hibernate: its NVIDIA driver does not save the GPU
  memory (`powerManagement.enable = false`).
- Nix collects garbage by itself when less than 5 GB are free during a build
  (`min-free`/`max-free` in `components/nix.nix`).

### Testing in a VM

```sh
nix run .#nixosConfigurations.laptop.config.system.build.vmWithDisko
```

Works for every host (desktop, laptop, servers). The LUKS passphrase is
`disko`; log in as `flodet` with the config's password (workstations; servers
have no password). Disk size (room for swap), memory and the desktop's NVIDIA
assertion are preset for this VM. Secrets are missing in it (the VM's key is
not registered), which is expected.

### Reinstalling a host by hand

Easiest is the installer stick (docs/installer.md): it automates the steps
below and is the only way for `desktop`, whose data disk is formatted with a
key file that only `install-host` creates and stores
(`components/data-disk.nix`). Switching an existing ext4 install to this
config does **not** work: never run `nixos-rebuild switch` on a host that has
not been reinstalled onto this layout.

`system.stateVersion` (and home-manager's `home.stateVersion`) stays the
release of the machine's first install; it is never raised afterwards, also
not by a reinstall (AGENTS.md, "Conventions").

1. Back up `/home/flodet` (including `~/.gnupg`) and, if wanted,
   `/etc/NetworkManager/system-connections` and `/var/lib/libvirt`. Docker
   is rootless: its data is in `~/.cache/docker`, not in the `/home`
   snapshots.
2. Boot a NixOS installer, get this repo onto it, and check the target disk
   with `lsblk` (it must match `device` in the host's `default.nix`).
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
   machine, docs/secrets.md, "Add or reinstall a host"):
   ```sh
   sudo mkdir -p /mnt/persist/var/lib/sops-nix
   sudo nix --extra-experimental-features "nix-command flakes" shell nixpkgs#age \
     -c age-keygen -o /mnt/persist/var/lib/sops-nix/key.txt   # prints the public key
   # then: sops-register-host <host> <pubkey>
   ```
   Skipping this still boots, but secrets (e.g. the Mullvad login) stay
   missing until the key is registered and you switch again.
6. Install and reboot. This needs a network: `--flake` evaluates against the
   still empty `/mnt` store and fetches the flake inputs. Offline, use the
   installer stick (`install-host` builds in the stick's store first):
   ```sh
   sudo nixos-install --flake .#<HOST> --no-root-passwd
   ```
