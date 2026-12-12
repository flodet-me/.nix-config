# Secrets

Passwords, tokens and keys the hosts need are encrypted with
[sops](https://github.com/getsops/sops) and live in a private repository,
checked out at `~/.nix-secrets`. Each host decrypts its own with
[sops-nix](https://github.com/Mic92/sops-nix). You need this page to change a
secret, add one, or add or remove a host.

Why: [ADR 0003](adr/0003-secrets-sops.md); why a separate private
repository: [ADR 0015](adr/0015-private-secrets-repo.md).

## What you need

- `~/.nix-secrets`: a checkout of `github.com/flodet-me/.nix-secrets`. An
  install from the stick makes it; else
  `git clone git@github.com:flodet-me/.nix-secrets.git ~/.nix-secrets`.
- The YubiKey and its PIN (and a touch, if it blinks).
- The dev shell in `~/.nix-config` for `sops-sync` and `sops-register-host`.

## Change a secret

1. Edit the file. `sops` opens it decrypted in your editor and encrypts it
   again when you save. It comes with the dev shell of `~/.nix-config`:
   ```sh
   cd ~/.nix-secrets
   nix develop ~/.nix-config      # if this shell has no sops
   sops hosts/_shared/users/flodet/user-secrets.yaml
   ```
2. Commit it, lock the new commit in `~/.nix-config`, and push both, the
   secrets first:
   ```sh
   cd ~/.nix-secrets && git add -A && git commit -m "..."
   cd ~/.nix-config && nix flake update secrets && git commit -m "secrets: update" flake.lock
   git -C ~/.nix-secrets push && git push      # when online
   ```
3. Rebuild: `update` on a workstation; deploy a server (docs/cloud.md).

Builds use only what is committed and locked: until
`nix flake update secrets` runs, they keep the old secrets. It locks the local
`HEAD`, pushed or not.

To try an uncommitted change in one build, add
`--override-input secrets path:$HOME/.nix-secrets`. Do not commit the
`flake.lock` this leaves.

## Add a new secret

1. Add the key and its value with `sops <file>` (as above). A server's
   secrets go into `hosts/<server>/secrets.yaml`.
2. Declare it in a NixOS module and give programs its path, never its value:
   ```nix
   # module arguments: { fromSecrets, ... }
   sops.secrets.my-token = {
     sopsFile = fromSecrets "hosts/_shared/users/flodet/user-secrets.yaml";
     owner = "flodet"; # omit for root-only
   };
   # then: config.sops.secrets.my-token.path  (= /run/secrets/my-token)
   ```
   In home-manager modules use `osConfig.sops.secrets.<name>.path`. Pass the
   file path to programs rather than the value in an environment variable.
3. Add the same key name, with a fake value, to the stub in this repository
   (`secrets-stub/`, same file path as in `~/.nix-secrets`). Without it CI
   and jails fail at sops-nix's build-time check.
4. Commit, lock, push and rebuild as in "Change a secret".

## Add or reinstall a host

Usually nothing to do by hand:

- **From the installer stick** (docs/installer.md): `install-host` makes the
  host's key and registers it, and the setup window at the first login
  (`nix-config-register --interactive`) finishes it with network and the
  YubiKey and offers to push.
- **A cloud server:** `provision-server` (docs/cloud.md).

By hand, for a host that is already running (YubiKey plugged in):

1. Get its public key on that host:
   `sudo nix shell nixpkgs#age -c age-keygen -y /persist/var/lib/sops-nix/key.txt`
2. In `~/.nix-config`, register it:
   ```sh
   sops-register-host <host> <age-pubkey>
   ```
   It writes `keys/hosts/<host>.age` and runs `sops-sync`, which lists the
   change and asks:
   ```text
   New access (not in /home/flodet/.nix-secrets's committed .sops.yaml):
     age1...  (keys/hosts/<host>.age ) may decrypt (hosts/_shared|home)/.*secrets\.yaml$
   Grant this? [y/N]
   ```
   Answer `y` if the key is the one from step 1, then the PIN. It prints
   `re-encrypted <file>` per file and ends with `Done. Commit keys/hosts here; ...`.
3. Commit `.sops.yaml` and the secrets files in `~/.nix-secrets`, then here
   `nix flake update secrets` and commit `flake.lock` and
   `keys/hosts/<host>.age`. Push both and rebuild the host.

A reinstall overwrites the host's key file: keys go by host name.

## Remove a host

1. Delete `keys/hosts/<host>.age`.
2. Run `sops-sync` (YubiKey). A server's own `hosts/<host>/secrets.yaml`, if
   still there, is then encrypted for the admins only.
3. Change every secret the host could read: it may have kept a copy.
   `sops rotate -i <file>` also gives a file a new data key.
4. Commit, lock and push as in "Change a secret".

## On another workstation

After `git pull` in `~/.nix-config`, also run `git -C ~/.nix-secrets pull`.
`flake.lock` may name a secrets commit that only the pull brings.

## A YubiKey is lost

Use a spare. The admin key in `keys/admins` is one OpenPGP key whose subkeys
are on more than one YubiKey, so the spares decrypt everything and nothing
needs re-encrypting. The lost YubiKey still holds the same key, guarded by
its PIN.

If all of them are lost, or the lost one's PIN may be known, the old key is
burnt: it still opens every secrets file in the repository's history. Then:

1. Make a new admin key on new YubiKeys (more than one again, `docs/yubikey.md`)
   and put it in `keys/admins` and `keys/flodet.asc`, its SSH key in
   `keys/flodet-ssh.pub` and on GitHub. The servers let in only the old SSH
   key: deploy them while an old YubiKey still works, else first add the new
   key by hand at their console (the provider's web console, moon's screen).
2. Give every secret a new value where it comes from (a new Mullvad account
   key, new backup credentials, ...) and write each secrets file again with
   it, as in "Add a new secret".
3. `sops-sync`, then commit, lock and push as in "Change a secret".

## If something goes wrong

| You see                                                                                         | Probable cause                                                      | What to do                                                        |
| ----------------------------------------------------------------------------------------------- | ------------------------------------------------------------------- | ----------------------------------------------------------------- |
| `Invalid ID`, or `FAILED. If gpg said 'Invalid ID' the PIN prompt timed out`                    | YubiKey missing, or the PIN prompt timed out or showed up elsewhere | "PIN prompt doesn't show up" below, then run it again             |
| `not granted: nothing re-encrypted, ...` or `no terminal to confirm them: run sops-sync in one` | new access, and no `y` (or no terminal to ask in)                   | run it again in a terminal and answer `y`, if the access is right |
| `<host> can NOT decrypt <file>`                                                                 | the private key does not match the registered one                   | check both keys, register again                                   |
| `keys/hosts/<host>.age: no nixosConfigurations.<host> in flake.nix`                             | a key file of a host that is not in `flake.nix`                     | delete the key file, or add the host                              |
| `not an age public key` / `invalid host name`                                                   | a wrong argument (or key file)                                      | the key starts with `age1`; host names are `a-z`, `0-9`, `-`      |
| `run inside the nix-config repo` / `no checkout of the secrets repository`                      | wrong directory / no `~/.nix-secrets`                               | `cd ~/.nix-config` / clone it ("What you need")                   |
| `Cannot find Git revision`                                                                      | `~/.nix-secrets` lacks the commit `flake.lock` names                | `git -C ~/.nix-secrets pull`                                      |
| `flake.lock locks the input secrets as 'path', not git`                                         | a lock left by `--override-input`                                   | `nix flake update secrets`                                        |
| `secrets files belong in the secrets repository`, `not a sops file`, `plaintext values above`   | a secrets file here, or one not (fully) encrypted                   | move it to `~/.nix-secrets`; encrypt it with `sops`               |
| CI or a jail fails at sops-nix's check of a secrets file                                        | a declared key is missing in `secrets-stub/`                        | add it there ("Add a new secret", step 3)                         |
| A service lacks its secret (e.g. no Mullvad login)                                              | the host's key is not registered, or not deployed since             | "Add or reinstall a host", then rebuild                           |

### PIN prompt doesn't show up / "Invalid ID"

gpg reports a missing PIN prompt (timed out) as
`public key decryption failed: Invalid ID`. The prompt goes to the terminal or display gpg-agent last saw.
`sops-sync` points it at its own terminal; elsewhere run
`gpg-connect-agent updatestartuptty /bye` in the terminal you are using.

## How it works

### Where things live

- The encrypted `*secrets.yaml` files and the generated `.sops.yaml` are in
  the private repository `github.com/flodet-me/.nix-secrets`, at
  `~/.nix-secrets`: `hosts/_shared/**` and `home/**` for the workstations,
  `hosts/<server>/secrets.yaml` per server.
- This repository has only public parts: `keys/` (recipients), the scripts,
  the docs and `secrets-stub/`. `checks.sops-encrypted` fails if a
  `*secrets.yaml` turns up anywhere else in it.
- The flake reads the local checkout as its input `secrets`
  (`git+file:///home/flodet/.nix-secrets`, locked to a commit in
  `flake.lock` like any input). Evaluating needs no network and no YubiKey,
  only the locked commit in `~/.nix-secrets`. GitHub is just its git remote,
  for sync and backup.
- Modules take one file of it with `fromSecrets "<path>"` (a module
  argument, `flake.nix`). That copies only this file into the store, so a
  closure never carries the other hosts' secrets.
- Only the workstations have `~/.nix-secrets`. **CI and jails** build against
  `secrets-stub/` instead (`--override-input secrets path:./secrets-stub`;
  the Check does it by itself in a jail, with `--stub-secrets` elsewhere).
  The stub has the same key names with fake values that nothing can decrypt.
- `flake.lock` must always lock `secrets` as the git repository: the Check
  and CI fail on a `path:` lock (left by `nix flake lock --override-input`).
- `nix flake check` and CI fail if a secrets file (of the input or the stub)
  contains plaintext.

### Encryption and recipients

- Each value in a `*secrets.yaml` is encrypted with a random data key. That
  data key is stored in the file once per recipient, encrypted to that
  recipient's public key. Any **one** recipient can decrypt.
- Recipients, one source per kind:
  - `keys/admins`: on **every** file. The YubiKey OpenPGP key, whose
    subkeys are on more than one YubiKey, so losing one loses nothing (user,
    2026-12-12). Used to edit secrets and to add hosts.
  - `keys/hosts/<host>.age`: one public age key per host, **by host name**.
    Reinstalling a host overwrites its file; deleting it removes the host.
- Which files a host may read follows its `host.role` (set in its config):
  `workstation` reads `hosts/_shared/**` and `home/**`, `server` reads only
  `hosts/<host>/secrets.yaml`.
- The private host key lives on the host at
  `/persist/var/lib/sops-nix/key.txt` (`/var/lib/sops-nix/key.txt` without
  impermanence), root-only, never in a repository.
  sops-nix decrypts into `/run/secrets/<name>` (RAM only). The config only
  references the path, so no secret ends up in `/nix/store`.

### sops-sync

`scripts/sops-sync/sops-sync.sh`, run in `~/.nix-config`:

- It generates `~/.nix-secrets/.sops.yaml` from `keys/` and the roles (never
  edit it by hand) and re-encrypts every secrets file there to exactly those
  recipients (`sops updatekeys`, YubiKey). Running it again changes nothing,
  so recipients never pile up.
- Access the committed `.sops.yaml` does not grant yet (a new key in `keys/`,
  or a host that changed role) is listed first and needs a typed `y`: the key
  files are in this repository, which agents edit. Without a terminal, or
  without the `y`, it puts `.sops.yaml` back as committed and stops (exit 1).
  `nix-config-register` passes `--allow-host <host>`, so its own host's new
  key needs no confirmation.
- Options: `--secrets DIR` (another checkout), `--no-reencrypt` (only write
  `.sops.yaml`), `--verify HOST KEYFILE` (check that this private key
  decrypts the host's files; prints `OK: <host> can decrypt its N secrets file(s)`),
  `--allow-host HOST`.
- `sops-register-host [--repo DIR] [--secrets DIR] [--verify-key KEYFILE] <host> <age-pubkey>`
  writes the key file and runs `sops-sync`. `install-host` and
  `provision-server` use it too.

### The installer's offline copy

`install-host` gives a new machine its own `~/.nix-secrets` (one local
commit, re-encrypted for its key) with `~/.nix-config` locked to it, so it
has its secrets from the first boot and rebuilds without network.
The setup window at the first login (`nix-config-register --interactive`)
later moves it onto GitHub's history (the install's commit stays on the
branch `install/<host>`), commits both repositories and offers to push them. Details: docs/installer.md, "How it works".

### Files

In `~/.nix-secrets`:

| File                                           | Contents                                                                                                                                                                           |
| ---------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `hosts/_shared/users/flodet/user-secrets.yaml` | `mullvad-account-key` (used). `home-location` and `weather-api-key` are not declared anywhere since the Hyprland config was removed: delete both keys with `sops` when convenient. |
| `hosts/<server>/secrets.yaml`                  | that server's secrets (docs/cloud.md)                                                                                                                                              |

### The login password is not a secret

It is `123456789` on purpose, set in `hosts/_shared/users/flodet/default.nix`.
It only guards the screen lock and `sudo` at the keyboard (sshd is off on the
workstations, servers have no password), and the disk's LUKS encryption
protects the data. Switch to a hashed password from sops
(`hashedPasswordFile`) before ever enabling sshd on a workstation.

### Not done yet

- **Rotation after the move.** The public history of this repository keeps
  the old ciphertext of `user-secrets.yaml` (ADR 0015): change every secret
  that was in it and is still valid.
