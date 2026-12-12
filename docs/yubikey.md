# YubiKey

The [YubiKey](https://www.yubico.com/) holds your OpenPGP key. It signs git
commits, logs you in over SSH (`moon`, `vps`), and decrypts and re-encrypts
the secrets (`sops`, `sops-sync`, `nix-config-register`). It does not unlock
the disk. On `desktop` and `laptop` it works with no setup: plug it in.

## Check that it works

```sh
gpg --card-status          # shows the card and its three keys
ssh-add -L                 # lists the SSH key, the same as keys/flodet-ssh.pub
git log --show-signature -1   # after a commit: "Good signature"
```

## If something goes wrong

| You see                                                                      | Probable cause                                                         | What to do                                                                         |
| ---------------------------------------------------------------------------- | ---------------------------------------------------------------------- | ---------------------------------------------------------------------------------- |
| Signing or SSH fails although the YubiKey is plugged in                      | gpg has not seen the card yet (no key stubs)                           | `gpg --card-status` (the user service `yubikey-learn` normally does this)          |
| `ssh-add -L` shows no key or another one                                     | `SSH_AUTH_SOCK` points at another agent                                | log out and in; it must be `$XDG_RUNTIME_DIR/gnupg/S.gpg-agent.ssh`                |
| scdaemon cannot reach the key while Yubico Authenticator or another app runs | exclusive card access                                                  | already handled here (`pcsc-shared`); on another machine set it in `scdaemon.conf` |
| sops fails to decrypt with "Invalid ID"                                      | `throw-keyids` in `gpg.conf` (anonymous recipients)                    | remove `throw-keyids`; this config never sets it                                   |
| A commit seems to hang over SSH or on a TTY in Neovim                        | pinentry falls back to its terminal prompt, which neogit does not show | commit from a shell there (docs/neovim.md)                                         |

## Another machine (not installed from this config)

1. Import the public key:
   ```sh
   gpg --import keys/flodet.asc
   ```
2. Trust it fully:
   ```sh
   gpg --edit-key 0x3AA38E98CA2AE31F
   ```
   (or the id shown under `General key info` in `gpg --card-status`) and
   type `trust`, `5`, `y`, `save`.
3. Plug in the YubiKey and run `gpg --card-status` once.
4. For SSH: turn on gpg-agent's SSH support (`enable-ssh-support` in
   `~/.gnupg/gpg-agent.conf`) and point `SSH_AUTH_SOCK` at
   `gpgconf --list-dirs agent-ssh-socket`. Check with `ssh-add -L`.

Adding the authentication keygrip to `~/.gnupg/sshcontrol` is not needed:
gpg-agent always offers the keys of a plugged-in card, and `sshcontrol` is
deprecated (`man gpg-agent`, "Active cards"). If a guide asks for it, the
keygrip is `9D5306290C2EDF52217847F76830B6798A2C2DB5`
(`gpg --list-keys --with-keygrip`, the `[A]` subkey).

## How it works

- The key: primary `0x3AA38E98CA2AE31F` (`flodet <inbox@flodet.me>`), with
  subkeys for signing `0xB39042889DD7D4BA` (git's `signingkey`), encryption
  `0x532B59762527E7DF` (sops, `keys/admins`) and authentication
  `0x5BD243660C3633FE` (SSH, `keys/flodet-ssh.pub`). The subkeys expire
  2029-02-07. They are on more than one YubiKey: the spares are the backup.
- User side (`home/flodet/_shared/components/yubikey-gpg.nix`):
  `programs.gpg.publicKeys` imports `keys/flodet.asc` with full trust;
  scdaemon with `disable-ccid` and `pcsc-shared`; gpg settings from
  drduh's `gpg.conf`; gpg-agent with SSH support, `defaultCacheTtl = 60` and
  `maxCacheTtl = 120`, and `pinentry-gnome3` (curses without a display); `SSH_AUTH_SOCK` set for GUI apps too.
  gpg uses the card's keys only after it has seen the card once
  (`gpg --card-status` makes the key stubs): the user service
  `yubikey-learn` runs it at login and whenever the YubiKey is plugged in.
- System side (`hosts/_shared/components/yubikey-gpg.nix`): `pcscd`, the udev
  rule that starts `yubikey-learn` on plug-in (vendor `1050`), and GNOME's
  SSH agent turned off, so it does not hide gpg-agent's key.
- Touch for every SSH login: docs/cloud.md (`ykman openpgp keys set-touch aut on`).

## Resources

- https://github.com/drduh/YubiKey-Guide
- https://developer.okta.com/blog/2021/07/07/developers-guide-to-gpg#enable-your-gpg-key-for-ssh
- https://gist.github.com/mcattarinussi/834fc4b641ff4572018d0c665e5a94d3
