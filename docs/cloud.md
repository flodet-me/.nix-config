# Cloud servers

The servers are `vps` (a template for Hetzner Cloud) and `moon` (the home
server). Both use the server base in `hosts/_shared/components/server/`. This
page covers installing a cloud server, finishing moon's install from the
stick, deploying changes, adding services and setting up backups.

## What you need

- The dev shell (`nix develop`, or direnv) in `~/.nix-config`.
- The YubiKey and its PIN: it registers the server's key in the secrets and
  is your only SSH login.
- A checkout of the secrets repository at `~/.nix-secrets` (docs/secrets.md).

## Install a new cloud server

1. **Create the VM** at the provider (Hetzner: any x86 image, e.g. Ubuntu).
   Add `keys/flodet-ssh.pub` as its SSH key, so you can log in as root once.
   Note its IPv4 address and IPv6 subnet.
2. **Add the host** to the repo:
   - copy `hosts/vps` to `hosts/<name>` and set the host name, IPv6, disk
     and services (the `TODO`s in the file);
   - set `system.stateVersion` to the current release (the template keeps
     the one it was written with, `26.05`);
   - add `<name> = mkHost { host = "<name>"; };` to `flake.nix`, and the
     address to `servers` in `hosts/_shared/components/server-access.nix`;
   - run `git add hosts/<name>`. Flakes ignore files git does not know.
3. **Check that you talk to the right machine.** Compare the fingerprint of
   the SSH host key from here:
   ```sh
   ssh-keyscan -t ed25519 <ipv4> | ssh-keygen -lf -
   ```
   with what the machine itself shows in the provider's web console:
   `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`. They must match.
4. **Install** (YubiKey plugged in). This **wipes the server's disk**:

   ```sh
   provision-server <name> root@<ipv4>
   ```

   Answer the questions:

   | It asks                                    | You answer                                                                                  |
   | ------------------------------------------ | ------------------------------------------------------------------------------------------- |
   | `Type the host name (<name>) to continue:` | `<name>`                                                                                    |
   | `Grant this? [y/N]`, after a `New access`  | `y` if the list names only `keys/hosts/<name>.age` and `keys/admins`; then the PIN if asked |

   Each step starts with `==> `. It worked when it ends with
   `Done. Next steps:`.

5. **Publish the new keys:**
   ```sh
   cd ~/.nix-secrets && git add -A && git commit -m "<name>: register sops host key" && git push
   cd ~/.nix-config && nix flake update secrets
   git add flake.lock keys/hosts/<name>.age hosts/<name> flake.nix hosts/_shared/components/server-access.nix
   git commit -m "<name>: new server" && git push
   ```
6. **Rebuild your workstation** with `update`, so it knows the server's host
   key. Then `ssh <name>` logs you in without asking about the host key.

## Finish a server installed from the stick (moon)

`install-host moon` (docs/installer.md) makes moon's keys during the install
and ends with the commands below, filled in with the values to compare.

1. On your workstation, in `~/.nix-config`, fetch the two public keys. The
   options skip the old pinned host key just for this once:
   ```sh
   once=(-o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/dev/null -o GlobalKnownHostsFile=/dev/null)
   scp "${once[@]}" moon:.nix-config/keys/hosts/moon.age keys/hosts/
   scp "${once[@]}" moon:.nix-config/hosts/moon/ssh_host_ed25519_key.pub hosts/moon/
   ```
2. **Compare** them with what `install-host` printed. Nothing verified this
   connection, and the secrets get encrypted to this key:
   ```sh
   ssh-keygen -lf hosts/moon/ssh_host_ed25519_key.pub   # the fingerprint it printed
   cat keys/hosts/moon.age                              # the "public key:" it printed
   ```
3. Re-encrypt with the YubiKey: `sops-sync`. At `Grant this? [y/N]` answer
   `y` if it names `keys/hosts/moon.age`.
4. Publish both repositories and rebuild your workstation:
   ```sh
   cd ~/.nix-secrets && git add -A && git commit -m "moon: register sops host key" && git push
   cd ~/.nix-config && nix flake update secrets
   git add flake.lock keys/hosts/moon.age hosts/moon/ssh_host_ed25519_key.pub
   git commit -m "moon: register keys" && git push
   ```
   Then run `update`, so your workstation pins moon's new host key.
5. Deploy moon once (next section), so it runs the current config.

## Deploy a change

From your workstation, in `~/.nix-config`, after committing:

```sh
nixos-rebuild switch --flake .#<name> --target-host <name> --sudo --use-substitutes
```

It builds here, copies to the server and activates. With `--use-substitutes`
the server downloads what the binary caches have instead of getting it from
your workstation.

- Try without making it the boot default: `nixos-rebuild test` with the same
  options.
- Go back: `nixos-rebuild switch --rollback --target-host <name> --sudo`, or
  pick an older generation in the boot menu (provider's web console).
- After a new service has run for a while: `ssh <name> fs-diff` lists what
  it wrote outside the kept paths (docs/impermanence.md).

## Add a service

1. Enable the NixOS module and let it listen on localhost only:
   ```nix
   services.uptime-kuma = {
     enable = true;
     settings.HOST = "127.0.0.1";
     settings.PORT = "3001";
   };
   ```
2. Publish it over HTTPS (Caddy, Let's Encrypt; opens ports 80 and 443):
   ```nix
   server.web = {
     email = "admin@example.org";
     sites."status.example.org".port = 3001;   # or .root = "/var/lib/www" for static files
   };
   ```
3. Deploy (above).

Its state in `/var/lib` is kept without listing it, and backed up once
backups are on ("Set up backups"). Checklist:

- [ ] listens on 127.0.0.1, published via `server.web` (or a port opened
      only if it must be public)
- [ ] state under `/var/lib` (check `ssh <name> fs-diff` after a day)
- [ ] secrets as sops file paths: `sops.secrets.<name>.sopsFile = fromSecrets "hosts/<host>/secrets.yaml";`,
      then pass `config.sops.secrets.<name>.path` to the service, never the
      value
- [ ] restore tested once

## Set up backups

Backups are off on moon and vps today. To turn them on:

1. **Pick a target:** a Hetzner Storage Box (SFTP, port 23, cheap, same
   provider: fine for a start) or an S3-compatible bucket at a _different_
   provider (better: you survive losing the whole account).
2. **Add the secrets** in `~/.nix-secrets`: `sops hosts/<name>/secrets.yaml`
   (then commit, push and `nix flake update secrets`, docs/secrets.md):
   ```yaml
   restic-repository: sftp://uXXXXXX@uXXXXXX.your-storagebox.de:23//backups/<name>
   restic-password: <long random string, ALSO in your password manager>
   restic-ssh-key: |             # Storage Box only (backup.sftpKey = true)
     -----BEGIN OPENSSH PRIVATE KEY-----
     ...
   restic-env: |                 # S3/B2 only (backup.withEnvironment = true)
     AWS_ACCESS_KEY_ID=...
     AWS_SECRET_ACCESS_KEY=...
   ntfy-url: https://ntfy.sh/<long-random-topic>   # backup.notifyOnFailure = true
   ```
   For the Storage Box, make the key with `ssh-keygen -t ed25519 -N ""`, add
   its public half in the Storage Box settings, and pin the box's host key:
   `backup.sshKnownHosts = "<output of ssh-keyscan -p 23 uXXXXXX.your-storagebox.de>";`
3. **Turn it on** in the host: `backup.enable = true;` (the template already
   sets `backup.secretsFile`). Deploy, then run it once and test a restore:
   ```sh
   ssh <name> sudo systemctl start restic-backups-main
   ssh <name> sudo restic-main snapshots
   ssh <name> sudo restic-main restore latest --target /tmp/restore \
     --include /.snapshots/backup/persist/var/lib/<service>
   ```
4. **Alerts:** with `notifyOnFailure`, a failed backup, check or database
   dump sends a push notification; subscribe to the topic in the ntfy app.
   The topic name is the only secret, so make it long and random.

## If something goes wrong

`provision-server` ends a failure with
`provision-server FAILED (exit N) during: <step>`, shreds the private keys
it made, puts `flake.lock` back and says how to undo the public halves. Run
it again: new keys replace them. If SSH is broken after a deploy: "Security"
below, break-glass.

| You see                                                                      | Probable cause                                          | What to do                                                                                   |
| ---------------------------------------------------------------------------- | ------------------------------------------------------- | -------------------------------------------------------------------------------------------- |
| `.nix-secrets: no checkout of the secrets repository`                        | no `~/.nix-secrets`                                     | `git clone git@github.com:flodet-me/.nix-secrets.git ~/.nix-secrets`                         |
| `hosts/<name>/default.nix does not exist` or `path ... does not exist`       | host not copied, or not `git add`ed                     | step 2 of "Install a new cloud server"                                                       |
| `nixosConfigurations.<name> is missing in flake.nix`                         | not in `flake.nix`, or its config does not evaluate     | add it; the evaluation error is printed above                                                |
| `aborted, nothing was changed`                                               | host name mistyped                                      | run it again                                                                                 |
| `not granted: nothing re-encrypted, .sops.yaml is back to its committed ...` | no `y` at `Grant this?`                                 | run it again and answer `y`                                                                  |
| `FAILED. If gpg said 'Invalid ID' the PIN prompt timed out`                  | YubiKey missing, or PIN prompt not answered             | docs/secrets.md, "PIN prompt doesn't show up"; run it again                                  |
| failed `during: Installing <name> with nixos-anywhere (wipes the disk)`      | target not reachable as root over SSH, or a build error | the error is above; check `ssh root@<ipv4>`; run it again                                    |
| `could not restore flake.lock: git checkout flake.lock`                      | the cleanup could not copy it back                      | `git checkout flake.lock`                                                                    |
| `ssh <name>` asks `The authenticity of host ... can't be established`        | the workstation is not rebuilt with the pinned key yet  | answer no; commit and `update` first (step 5 and 6)                                          |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` after a reinstall                   | the workstation still pins the old host key             | fetch and compare the new key, commit, `update` (moon: "Finish a server installed from ...") |
| Service `restic-backups-main` failed: `latest snapshot contains nothing ...` | the backup came out empty                               | `ssh <name> journalctl -u restic-backups-main`; check `restic-repository` and the paths      |
| Build fails: `backup.sftpKey needs backup.sshKnownHosts`                     | an SFTP key without the pinned host key                 | set `backup.sshKnownHosts` (step 2 of "Set up backups")                                      |
| Build fails: `server.web.sites."<domain>": set exactly one of port or root`  | a site with both or neither                             | keep one of `port` and `root`                                                                |

## How it works

### Design

**Filesystem: btrfs with impermanence**, as on the workstations. The root is
replaced on every boot; only `/nix`, `/home`, `/persist` and the paths in
`impermanence/default.nix` survive (docs/impermanence.md). On a server this
gives:

- no configuration drift: anything not declared is gone after a reboot;
- small, complete backups: `/persist` and `/home` _are_ the state;
- consistent backups of running services from read-only btrfs snapshots;
- all of `/var/lib` is kept, so a new service needs no extra config;
- `fs-diff` shows state a new service writes that is not kept yet.

ext4 works too but has no snapshots; ZFS is overkill for one virtual disk.

**Disk encryption: off by default.** The provider controls the hypervisor
(and can read RAM), so LUKS mostly protects against discarded disks, while
every reboot would need a manual unlock. What matters is that data _leaving_
the server is encrypted: restic encrypts backups before upload. For LUKS
anyway: `encrypt = true` in the host's disko import, plus
`boot.initrd.network.ssh` to unlock remotely after a reboot.

moon is unencrypted on purpose: it must come back after a power cut without
someone typing a passphrase, and it has no TPM that could unlock a disk by
itself (only the laptop has one, used for Secure Boot measurements, not to
unlock: docs/secure-boot.md). It holds nothing secret (no secrets yet, the
config is in git); a stolen disk would expose its age key and SSH host key,
which you replace by reinstalling.

**Access: one hardware key, no passwords.**

- Login only as `flodet`, only with the YubiKey's SSH key
  (`keys/flodet-ssh.pub`, the gpg auth subkey). No root login, no passwords
  anywhere (`hashedPassword = "!"`). Agent forwarding is off on the server.
- `sudo` needs no password: the only way in is already the hardware key.
- Turn on touch-to-use once, so malware on a workstation cannot use the key
  silently: `ykman openpgp keys set-touch aut on`.
- The server's SSH host key is made on your workstation before the install
  and pinned on the workstations (`programs.ssh.knownHosts` in
  `server-access.nix`), so every login after the install is verified.
- The install itself is not verified: nixos-anywhere connects to the target
  (the stock image or rescue system, then the installer it boots into) with
  `StrictHostKeyChecking=no` and sends the server's private keys over that
  connection. Step 3 of "Install a new cloud server" covers the first
  connection, not the one after the switch to the installer: reinstall (new
  keys) if anything about the install looked odd.
- A server installed from the stick (moon) makes its keys during the
  install; you compare them after fetching ("Finish a server installed from
  the stick").

**Secrets:** each server has its own `hosts/<host>/secrets.yaml` in the
private secrets repository (`~/.nix-secrets`, docs/secrets.md), readable only
by that server and the YubiKey. Servers cannot read workstation secrets.

**Updates are pushed, not pulled:** no `autoUpgrade`; you deploy from a
workstation after building there (and CI builds it too). Servers never commit:
on moon, the system service `nix-config-checkout`
(`server/nix-config-checkout.nix`) only turns the installer's copy into a
read-only checkout of GitHub's main.

### provision-server

`scripts/provision-server/provision-server.sh` makes the server's sops key
(age) and SSH host key in a temporary directory, registers the sops key
(`sops-register-host`: the server's own rule in `~/.nix-secrets/.sops.yaml`,
re-encrypted, checked that it decrypts), writes the public host key to
`hosts/<host>/` (`git add -N`), then installs with nixos-anywhere and copies
the keys to `/persist`. It installs from `~/.nix-secrets` as it is:
`flake.lock` points there meanwhile (nixos-anywhere has no
`--override-input`) and is restored afterwards, also on failure. Private
keys never touch the repo. Extra arguments go to nixos-anywhere (e.g.
`--ssh-port 2222`).

### Services

- **State:** `impermanence.persistVarLib` keeps all of `/var/lib`, where
  NixOS services keep their state, `DynamicUser` services included
  (`/var/lib/private`). `/etc`, `/root`, `/srv`, `/var/cache`, ... are still
  wiped on reboot.
- **Databases:** with `services.postgresql` and `backup.enable`, all
  databases are dumped daily at 01:15 to `/var/backup/postgresql` (kept),
  before the backup runs.
- **Web:** HSTS and other security headers, compression, HTTP/3 (UDP 443);
  certificates in `/var/lib/caddy`. Site-specific Caddy directives go in
  `sites.<domain>.extraConfig` (e.g. `basic_auth` for admin UIs).
- Prefer NixOS service modules over containers (systemd sandboxing, typed
  config). For containers use podman via `virtualisation.oci-containers`,
  volumes under `/var/lib/<name>`.
- Ports that are not web: open them explicitly
  (`networking.firewall.allowedTCPPorts`), only if they must be public.

Tested in a VM (2026-11-06): PostgreSQL, a `DynamicUser` app and a
`server.web` site survive a reboot and are in the backup; restore works.

### Backups

restic (`server/backup.nix`): daily at 02:00, deduplicated, encrypted
before upload. It snapshots `/persist` and `/home` read-only (consistent
while services run), backs up the snapshot, prunes (7 daily, 5 weekly, 12 monthly) and verifies 5% of the data each run.
A backup that comes out empty fails the unit instead of being reported as
success.

The backup contains the server's sops key (`/var/lib/sops-nix/key.txt`), so a
restored server can decrypt its secrets again. Keep the restic password
safe: it protects that key too.

### Security

Principles: nothing reachable that is not needed, every component with the
least rights that work, an audit trail, and no secret in plaintext anywhere
but RAM. Measured on the VM test server: Lynis hardening index 72 → 79,
Caddy's systemd exposure 7.8 ("exposed") → 1.4 ("ok").

| Area        | What (`server/default.nix`, `server/hardening.nix`, `server/web.nix`)                                                                                                                                |
| ----------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Exposure    | only 22 (+ 80/443 with sites) open; mDNS/LLMNR off; apps bind to 127.0.0.1. moon takes SSH, DNS and NTP only from private addresses (`hosts/moon/firewall.nix`)                                      |
| Login       | YubiKey SSH key only, only `flodet`, no passwords at all, no root login                                                                                                                              |
| SSH         | post-quantum KEX (mlkem768x25519), AEAD ciphers, local port forwarding only (no `-R`, tunnels, agent/X11/socket forwarding), 3 tries, idle timeout                                                   |
| Privileges  | `flodet` only in `wheel`; sudo-rs (memory-safe), executable only by wheel; Nix daemon only for wheel (wheel is trusted, for `--target-host` deploys)                                                 |
| Services    | Caddy sandboxed (read-only system, only `CAP_NET_BIND_SERVICE`, syscall filter, no W^X memory); NixOS modules bring their own sandboxing                                                             |
| Kernel      | sysctls against info leaks and local privilege escalation (kexec, BPF, userfaultfd, ptrace, perf), no redirects/source routing; risky protocols and filesystems blocked even for explicit `modprobe` |
| Filesystems | `/home`, `/persist` nosuid,nodev; `/dev/shm` noexec; `/tmp` tmpfs; root wiped on boot                                                                                                                |
| Secrets     | sops, decrypted to RAM only, per-server file; no core dumps                                                                                                                                          |
| Audit       | auditd: every command run as root by a user (`sudo ausearch -k root-cmds -i`), access to SSH host key and sops key                                                                                   |
| Updates     | deployed from the workstation, built locally and in CI                                                                                                                                               |

Not done on purpose (would break things or does not apply): hardened kernel
(breaks some services), `lockKernelModules` (nftables loads modules on
demand), password policies (there are no passwords), GRUB password (the
provider controls the console anyway).

Hardening a service of your own (systemd unit): start from

```nix
systemd.services.myapp.serviceConfig = {
  DynamicUser = true;              # throwaway user, state in /var/lib/private/myapp
  StateDirectory = "myapp";
  ProtectSystem = "strict";
  ProtectHome = true;
  PrivateTmp = true;
  PrivateDevices = true;
  NoNewPrivileges = true;
  CapabilityBoundingSet = "";
  RestrictAddressFamilies = [ "AF_INET" "AF_INET6" "AF_UNIX" ];
  SystemCallFilter = [ "@system-service" "~@privileged" ];
  MemoryDenyWriteExecute = true;
};
```

and check with `systemd-analyze security myapp` (aim for < 3).

Your part:

- YubiKey touch-to-use (above).
- Deploy updates regularly (`nix flake update`, build, deploy): that is
  where security fixes come from (docs/security-updates.md).
- Break-glass: there is no console password. If SSH is broken, boot the
  provider's rescue system, mount the disk and fix or roll back (older
  generations in the boot menu also work from the provider's console).

### Better than SSH on the internet (optional)

Put management on a private network: Tailscale/Headscale or plain WireGuard
on workstations and servers, then remove `openFirewall` from sshd and allow
SSH only on that interface (`networking.firewall.interfaces.<if>.allowedTCPPorts`).
Keep the Hetzner web console as the break-glass access.
