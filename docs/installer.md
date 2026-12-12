# Installing a machine from the USB stick

The stick installs `desktop`, `laptop` or `moon` without network: it carries
this repo, the secrets and everything the hosts need. It **erases the
machine's disks**. (`vps` is installed over the network: docs/cloud.md.)

## What you need

- A USB stick of **32 GB or more** (the image is about 17 GB).
- The YubiKey and its PIN.
- A backup of `/home/flodet` (including `~/.gnupg`) if the machine has data.
- About 30 minutes. Network is optional.

## 1. Make the stick

On a working machine, in `~/.nix-config`:

```sh
nix develop               # if direnv did not already enter the dev shell
make-installer-stick      # builds the image (10-30 min), then asks which stick
```

It lists the USB sticks (`Which device?`) and asks you to type the chosen
one again (for example `/dev/sda`): that stick is erased, written and read
back. Ready at `OK: /dev/sda verified`. The stick installs the config as it
was when you built it.

## 2. Install

1. Plug in the stick and the YubiKey, power on, press **F12** (ThinkPad) and
   pick the USB stick. Secure Boot must be off (the laptop's is turned on
   again after the install, docs/secure-boot.md).
2. A shell opens as user `nixos`. Run:
   ```sh
   sudo install-host laptop        # or desktop / moon
   ```
3. Answer the questions in this order:

   | It asks                                    | You answer                                                                 |
   | ------------------------------------------ | -------------------------------------------------------------------------- |
   | `Type the host name (laptop) to continue`  | `laptop` (last chance: the listed disks are erased after this)             |
   | the new disk passphrase, twice             | a passphrase you will type at every boot (keyboard layout: US)             |
   | `Register the new key and re-encrypt ...?` | `y`, then the YubiKey PIN                                                  |
   | `New access ... Grant this? [y/N]`         | `y` if it names `keys/hosts/laptop.age` (the new key of this machine)      |
   | `Pause to restore data into /mnt ...?`     | `n`, or `y` to copy a backup in from a second terminal (Alt+F2), see below |

4. It builds and installs (10-20 min) and ends with `Done. Reboot, ...` and
   what to do next. The same text is in `~/NEXT-STEPS.txt` on the new
   machine. Run `reboot` and pull the stick. On the laptop, the line
   `secure-boot: ... not the persisted one yet` in the output is expected.

To restore a backup during the pause: `rsync -aHAX /path/to/backup/home/ /mnt/home/`
(on the desktop, projects go to `/mnt/data/projects`, see "Desktop" below).

## 3. First boot

For `desktop` and `laptop`. On `moon`, run the commands `install-host`
printed at the end on your workstation instead (docs/cloud.md). Lost the
output? It is also in `~/NEXT-STEPS.txt` on the new machine.

1. Type the disk passphrase. (The YubiKey does not unlock the disk.)
2. Log in as `flodet`, password `123456789`. It is trivial on purpose: the
   disk passphrase is the real protection (docs/secrets.md).
3. A terminal window **"Set up this machine"** opens. Connect to the network
   and plug in the YubiKey, then follow it. It says what each step does and
   asks before it (`y`, Enter):
   - `~/.nix-config` becomes a git checkout of GitHub's main (network, no PIN);
   - the secrets are fetched from GitHub (YubiKey PIN: the SSH login);
   - they are re-encrypted so this machine can read them (YubiKey PIN:
     decrypting); both repositories are committed, unsigned, so no PIN.

   It ends with `Registered.` and the two commits.

4. At `Push now? [y/N]` type `y` to publish the new host key (PIN for the
   login). `n` prints the command for later:
   `git -C ~/.nix-secrets push origin main && git -C ~/.nix-config push origin main`.
5. **Laptop only:** turn on Secure Boot: docs/secure-boot.md, starting at
   its step 2 (this first boot was its step 1). The steps are in
   `~/NEXT-STEPS.txt` on the laptop too.

Done. What is left: logging in to accounts (browser, ...). Without network
the machine works fine too and rebuilds (`update`) from its own copies; the
window comes back at every login until step 3 is done, or run it yourself:
`cd ~/.nix-config && nix-config-register --interactive`.

## If something goes wrong

`install-host` always ends a failure with `install-host FAILED (exit N)
during: <step>`, cleans up, and can simply be run again (it erases the disk
again and starts over). Scroll up (Shift+PageUp) for the real error.

| You see                                                                   | Probable cause                                                                  | What to do                                                                                                                    |
| ------------------------------------------------------------------------- | ------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| The stick is not in the F12 menu, or "Security Violation"                 | Secure Boot is on; or the stick was not written completely                      | Secure Boot off in the firmware (F1); run `make-installer-stick` again                                                        |
| `no removable USB disk found` or `is too small`                           | stick not seen as a removable USB disk; smaller than 32 GB                      | another USB port or a bigger stick                                                                                            |
| `configured disk /dev/... does not exist here`                            | the machine's disk has another name than in its config                          | `lsblk`, then `sudo install-host laptop --disk /dev/nvme0n1` (the right name)                                                 |
| `disk ... of desktop does not exist here`                                 | the desktop's second disk (860 EVO) is missing                                  | connect it; it is part of the install                                                                                         |
| `aborted`                                                                 | the host name was mistyped                                                      | run it again                                                                                                                  |
| failed during `Partitioning and formatting`                               | passphrases did not match; disk too small for the swap file                     | run again; check the disk with `lsblk`                                                                                        |
| `WARNING: no YubiKey found` / `registering failed`                        | YubiKey not plugged in, wrong PIN, or `n` at `Grant this?`                      | nothing now, the install continues without secrets; fix it after the first boot (next row)                                    |
| `not an age public key: age1pq1...`                                       | a stick from before 2026-12-12, which took only classic keys                    | make a new stick (`make-installer-stick`), install again                                                                      |
| `Note: the secrets were NOT re-encrypted` at the end                      | the registration above did not happen                                           | nothing now; after the first boot do step 3, then `update`                                                                    |
| After the reboot no passphrase prompt, the firmware shows up              | the machine does not boot from the new disk yet                                 | F12, pick the disk ("Limine" on the laptop, "Linux Boot Manager" on the others)                                               |
| Passphrase is rejected at boot                                            | typed on a non-US layout (y/z, symbols differ)                                  | type it as on a US keyboard                                                                                                   |
| The setup window does not open at the login                               | the setup is done (no `~/.local/state/nix-config/setup-pending`), or no desktop | nothing to do; to run it anyway: `cd ~/.nix-config && nix-config-register --interactive`                                      |
| Notification "This machine is not set up yet"                             | the setup window was closed, or a step was declined or failed                   | click **Set up now**; or log in again; or `cd ~/.nix-config && nix-config-register --interactive`                             |
| `That failed (journalctl --user -u nix-config-checkout): no network yet?` | no network for the checkout                                                     | connect, then `y` at `Try again?`; `journalctl --user -u nix-config-checkout` has the error                                   |
| `No YubiKey found (gpg --card-status)`                                    | YubiKey not plugged in                                                          | plug it in, `y` at `Try again?`                                                                                               |
| `nix-config-register FAILED (exit N) during: ...`                         | a step failed (PIN cancelled, network gone, push refused)                       | Enter closes the window; run it again, it says what it stopped on (safe to repeat)                                            |
| `FAILED ... during: starting: it is already running in another window`    | a second setup window                                                           | use the other window, close this one                                                                                          |
| Stops `during: checking that ... has no uncommitted changes`              | `~/.nix-secrets` has changes nobody committed                                   | `git -C ~/.nix-secrets status`: commit your own work, or drop it with `git -C ~/.nix-secrets reset --hard`; then run it again |
| Stops at `main has commits origin/main lacks`                             | `~/.nix-secrets` has local work while GitHub moved on                           | commit or merge in `~/.nix-secrets` by hand, then run it again                                                                |

Don't push `~/.nix-config` before the setup said `Registered.`: until then its
lock points at a commit that exists only on this machine.

## How it works

Only needed to change or debug the installer.

- **Building it:** `nix build .#installer-iso` builds the image alone;
  `make-installer-stick --iso FILE` writes a built one, a device argument skips
  the question. `installer-vm` tries the stick in a QEMU window,
  `installer-vm --boot` boots what it installed. Config: `installer/`.
- **What `install-host` does:** lists the disks to erase, formats them with
  disko (LUKS on desktop and laptop, not on moon), makes the host's sops key
  in `/persist/var/lib/sops-nix/key.txt`, registers it
  (`sops-register-host`: `keys/hosts/<host>.age`, then `sops-sync` re-encrypts
  the secrets this host may read, PIN prompt) and checks the key decrypts
  them. Then it builds the system from what the stick carries
  (`installer/default.nix`, `storeContents`; the copy names the stick's
  revision in `.install-revision`, which `flake.nix` uses as
  `configurationRevision`), runs `nixos-install`, and closes the disks.
- **Secrets offline:** the stick has the secrets as they were when it was
  built. The install makes them a git repository at `~/.nix-secrets`, commits
  the registration and locks `~/.nix-config` to that commit, so the machine
  has its secrets and rebuilds from the first boot without network.
- **First login with network:** the user service `nix-config-checkout`
  (`scripts/nix-config-checkout`) clones GitHub's main into
  `~/.nix-config-checkout`, adds only what the install added
  (`keys/hosts/<host>.age`, the disk if `--disk` was used) and swaps it in
  with one rename; a stick older than the repo never overwrites newer files.
  It never touches a `~/.nix-config` that already has a `.git`, and retries
  every minute until it worked. Then `nix-config-register --lock-only`
  (`scripts/nix-config-checkout/register.sh`) locks the input `secrets` to
  `~/.nix-secrets` and commits; it never uses the YubiKey.
- **The setup window:** `install-host` leaves the marker
  `~/.local/state/nix-config/setup-pending`. While it is there, every login
  opens `kgx` with `nix-config-register --interactive` (autostart entry
  `~/.config/autostart/nix-config-setup.desktop`,
  `home/flodet/_shared/components/nix-config-checkout.nix`). It starts the
  checkout service and waits for it, then, asking first each time, fetches
  GitHub's secrets, keeps the install's commit as branch `install/<host>`,
  moves `main` onto GitHub's history, re-encrypts (`sops-sync`), commits
  both, removes the marker and offers to push. If `sops-sync` fails or is
  declined, `~/.nix-secrets` goes back to the commit it was on. A window that
  ends before the marker is gone starts the user unit
  `nix-config-setup-reminder`: a notification whose **Set up now** opens it
  again. Without a desktop (no `kgx`), run the command in any terminal. Tests
  run at build time (`checks.x86_64-linux.scripts`).
- **Restored backup with a checkout:** if `/home` was restored with a
  `~/.nix-config` that has a `.git`, the install puts its files into it (and
  the secrets into a restored `~/.nix-secrets` as branch `install/<host>`):
  the setup window runs in it as well (or `nix-config-register --interactive`).
- **Servers (`moon`):** the same without the YubiKey. On the first boot with
  network the system service `nix-config-checkout`
  (`hosts/_shared/components/server/nix-config-checkout.nix`) makes a
  read-only checkout with the host's new sops key and SSH host key
  (`hosts/<host>/ssh_host_ed25519_key.pub`) as local changes; servers never
  commit. `install-host` ends with the commands that fetch both to your
  workstation and the fingerprint and age key to compare them with (the fetch
  is not verified); then `sops-sync`, commit, push, `nix flake update secrets`
  and deploy (docs/cloud.md).
- **Failure safety:** a second `install-host` run wipes and starts clean;
  `provision-server` likewise names the step and shreds the keys it made.

## Making a host installable

The stick includes every host of this architecture with a disko layout.

1. Import the disk layout and the impermanence module (see
   `hosts/laptop/default.nix`, `hosts/vps/default.nix`):
   ```nix
   (import ../_shared/components/impermanence/disko.nix {
     device = "/dev/disk/by-id/...";   # `ls -l /dev/disk/by-id` on that machine
     swapSize = "8G";
     # encrypt = false;  biosBoot = true;   # e.g. servers / legacy BIOS
   })
   ../_shared/components/impermanence   # or ../_shared/components/server
   ```
   and remove `fileSystems`, `swapDevices` and LUKS devices from its
   `hardware-configuration.nix` (disko defines them now). No script needs
   editing: the LUKS name, the sops key path and the disk come from the config.
2. Check it in a VM:
   `nix run .#nixosConfigurations.<host>.config.system.build.vmWithDisko`.
3. Rebuild the stick. Its role (`host.role`, `server` via the server module)
   decides which secrets it gets.

Don't `nixos-rebuild switch` a running host onto a disko layout; reinstall it.

## Extra data disks

`hosts/_shared/components/data-disk.nix` adds one (LUKS, btrfs with zstd,
mounted at `/data`), as the desktop does with its 860 EVO. It is part of the
disko layout, so **every `install-host` run erases it too**; `--disk` only
changes the system disk.

`install-host` formats it with a random key stored on the encrypted system
disk (`/persist/etc/data-disk.key`); after boot `/etc/crypttab` opens it with
that key, so there is one passphrase at boot. It is `nofail`: if it is
missing, the machine boots without `/data`. **The key lives only on the
system disk**, so add a passphrase as a second way in, once, after the first
boot:

```sh
sudo cryptsetup luksAddKey /dev/disk/by-partlabel/disk-data-luks --key-file /persist/etc/data-disk.key
```

Then `sudo cryptsetup open /dev/disk/by-partlabel/disk-data-luks data-crypt`
with that passphrase opens it on any machine. (In a `vmWithDisko` VM the
password is `disko`.)

## Desktop

- `/data/steam` is the Steam library: add it once in Steam (Settings →
  Storage → add folder).
- `~/Projects` and `~/Games` are bind mounts of `/data/projects` and
  `/data/games` (`homeBinds` in `hosts/desktop/default.nix`). Restore projects
  into `/mnt/data/projects` during the install pause, not into
  `/mnt/home/…/Projects` (the mount would hide them).
- `~/.cache` is its own subvolume (desktop and laptop).
- **Not backed up by anything here:** `/data` (projects, games) and
  `~/.cache` are not in the `/home` snapshots. Keep projects in git and push.
