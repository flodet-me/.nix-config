# Secrets

Secrets are encrypted with [sops](https://github.com/getsops/sops) and decrypted
on each host by [sops-nix](https://github.com/Mic92/sops-nix).

Why: [ADR 0003](adr/0003-secrets-sops.md); why in a separate private
repository: [ADR 0015](adr/0015-private-secrets-repo.md).

## Where they live

- The encrypted `*secrets.yaml` files and the generated `.sops.yaml` are in
  the **private repository** `github.com/flodet-me/.nix-secrets`, checked out
  at `~/.nix-secrets`. Same layout as before: `hosts/_shared/**` and `home/**`
  for the workstations, `hosts/<server>/secrets.yaml` per server.
- This repository has only public parts: `keys/` (recipients), the scripts,
  the docs, and `secrets-stub/` (fake values, see below). `checks.sops-encrypted`
  fails if a `*secrets.yaml` turns up anywhere else in it.
- The flake reads that **local checkout** as its input `secrets`
  (`git+file:///home/flodet/.nix-secrets`, locked to a commit in
  `flake.lock` like any input): evaluating needs no network and no YubiKey,
  only the locked commit in `~/.nix-secrets`. GitHub is just its git remote,
  for sync and backup. Modules take a file of
  it with `fromSecrets "<path>"` (a module argument, `flake.nix`), which
  copies only that file into the store, so a closure never carries the other
  hosts' secrets.
- Only the workstations have `~/.nix-secrets`. **CI and jails** build against `secrets-stub/`
  instead (`--override-input secrets path:./secrets-stub`; the Check does it
  by itself in a jail, `--stub-secrets` elsewhere). The stub holds the same
  key names with fake values; a new key that a host declares goes into the
  stub too, or CI fails at sops-nix's build-time check.
- `flake.lock` must always lock `secrets` to the git repository: the Check
  and CI fail on a local `path:` lock (left by `nix flake lock
--override-input`).

### After changing a secret or a recipient

```sh
cd ~/.nix-secrets && git add -A && git commit -m "..."
cd ~/.nix-config && nix flake update secrets && git commit -m "secrets: update" flake.lock
git -C ~/.nix-secrets push && git push      # when online; secrets first
```

`nix flake update secrets` locks the local `HEAD`, pushed or not; until it
runs, builds use the old secrets (uncommitted changes are never used). On
another workstation, after `git pull` here also `git -C ~/.nix-secrets pull`,
or the build stops with "Cannot find Git revision". To try an uncommitted
change for one build: `--override-input secrets path:$HOME/.nix-secrets`.

## How it works

- Each value in a `*secrets.yaml` is encrypted with a random data key. That
  data key is stored in the file once per recipient, encrypted to that
  recipient's public key. Any **one** recipient can decrypt.
- Recipients, one source of truth per kind:
  - `keys/admins`: on **every** file (YubiKey PGP key; optionally an offline
    backup age key). Used to edit secrets and to add hosts.
  - `keys/hosts/<host>.age`: one public age key per host, **by host name**.
    Reinstalling a host overwrites its file; deleting it removes the host.
  - Which files a host may read follows its `host.role` (set in its config):
    `workstation` reads `hosts/_shared/**` and `home/**`, `server` reads only
    `hosts/<host>/secrets.yaml`.
- **`sops-sync`** (run in `~/.nix-config`) generates `~/.nix-secrets/.sops.yaml`
  from those (never edit it by hand) and re-encrypts every secrets file there
  to exactly those recipients (YubiKey); `--secrets DIR` names another
  checkout. Running it again changes nothing, so recipients never accumulate.
  Access the secrets repository's committed `.sops.yaml` does not grant (a
  new key in `keys/`, or a host that changed role) is listed first and needs a
  typed `y`: those files are in this repository, which agents edit. Without a
  terminal it stops instead; `nix-config-register` passes `--allow-host
<host>` so its own host's new key needs no confirmation.
- The private host key lives on the host at `/persist/var/lib/sops-nix/key.txt`
  (`/var/lib/sops-nix/key.txt` without impermanence), root-only, never in the
  repo. sops-nix decrypts into `/run/secrets/<name>` (RAM only); config only
  references the path, so nothing ends up in `/nix/store`.
- `nix flake check` / CI fail if a secrets file (of the input or the stub)
  contains plaintext.

Files (in `~/.nix-secrets`):

| File                                           | Contents                                                                                                                                                                           |
| ---------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `hosts/_shared/users/flodet/user-secrets.yaml` | `mullvad-account-key` (used). `home-location` and `weather-api-key` are not declared anywhere since the Hyprland config was removed: delete both keys with `sops` when convenient. |
| `hosts/<server>/secrets.yaml`                  | that server's secrets (`docs/cloud.md`)                                                                                                                                            |

The **login password is not a secret**: it is `123456789` on purpose, set in
`hosts/_shared/users/flodet/default.nix`. It only guards the screen lock and
`sudo` at the keyboard (sshd is off on the workstations, servers have no
password), and the disk's LUKS encryption protects the data. Switch to a hashed
password from sops (`hashedPasswordFile`) before ever enabling sshd on a
workstation.

## Everyday use

```sh
cd ~/.nix-secrets
sops hosts/_shared/users/flodet/user-secrets.yaml   # edit (YubiKey touch/PIN)
```

then commit, push and `nix flake update secrets` (above).

Declare a secret in a NixOS module and use its path:

```nix
# module arguments: { fromSecrets, ... }
sops.secrets.my-token = {
  sopsFile = fromSecrets "hosts/_shared/users/flodet/user-secrets.yaml";
  owner = "flodet"; # omit for root-only
};

# then: config.sops.secrets.my-token.path  (= /run/secrets/my-token)
```

From home-manager modules use `osConfig.sops.secrets.<name>.path`. Prefer
passing the file path to programs over putting the value in environment
variables.

## Hosts: add, reinstall, remove

Normally automatic:

- **Installed from the stick** (`docs/installer.md`), fully offline:
  `install-host` creates the key and re-encrypts the stick's secrets, which
  become the new machine's `~/.nix-secrets` (a local repository with one
  commit) with `~/.nix-config` locked to it, so the system has its secrets
  from the first boot and rebuilds without network, forever if it must.
  When it is online with the YubiKey, `nix-config-register` (automatic at
  the first such login, or by hand in `~/.nix-config`) puts this host's
  registration onto GitHub's history (the install's commit stays on the
  branch `install/<host>`), re-encrypts, relocks and commits both
  repositories; you push them.
- **Servers**: `provision-server` (`docs/cloud.md`).

By hand (dev shell, YubiKey plugged in):

```sh
sops-register-host <host> <age-pubkey>   # writes keys/hosts/<host>.age, runs sops-sync
sops-sync                                # after editing keys/admins or deleting a key file
```

then commit `keys/` here and `.sops.yaml` and the secrets files in
`~/.nix-secrets`, push both and update the lock (above), rebuild the host.
On a running host the key is `sudo age-keygen -y /persist/var/lib/sops-nix/key.txt`.

Removing a host: delete `keys/hosts/<host>.age`, `sops-sync`, and change any
secret it could read (it may have kept a copy). A server's own
`hosts/<host>/secrets.yaml` that is still there is then re-encrypted for the
admins only. `sops rotate -i <file>` also
gives the file a new data key.

## PIN prompt doesn't show up / "Invalid ID"

gpg reports a missing PIN prompt (timed out) as `public key decryption failed:
Invalid ID`. The prompt goes to the terminal/display gpg-agent last saw.
`sops-sync` points it at its own terminal; elsewhere run
`gpg-connect-agent updatestartuptty /bye` in the terminal you are using.

## Further hardening (not done yet)

- **Backup recipient.** Losing the YubiKey means no one can edit secrets or add
  hosts. Create an offline key (`age-keygen`), keep the private part on paper or
  in a password manager, add `age <public key>` to `keys/admins`, `sops-sync`.
- **Rotation after the move.** The public history of this repository keeps
  the old ciphertext of `user-secrets.yaml` (ADR 0015): change every secret
  that was in it and is still valid.
