# 0015: Secrets in a separate private repository

Date: 2026-12-09. Status: accepted, implemented ([secrets.md](../secrets.md)).
Amends [ADR 0003](0003-secrets-sops.md) (where the encrypted files live;
sops-nix, the recipients and `sops-sync` stay).

## Context

ADR 0003 kept the sops-encrypted `*secrets.yaml` in this public repository.
The values were safe, but anyone could read the secret names, the recipient
list and the ciphertext, and keep it: a future weakness in a recipient key
or a leaked YubiKey would expose every past version. The user asked to move
the secrets out of the public repository.

## Options

1. Keep them here (ADR 0003).
2. A private GitHub repository as a flake input, with a stub of fake values
   here for CI and jails:
   a. fetched from GitHub (`git+ssh`): every evaluation of a new rev needs
   SSH access (YubiKey) and the network;
   b. read from its local checkout (`git+file:///home/flodet/.nix-secrets`),
   GitHub only as that checkout's git remote.
3. A git submodule pointing at the private repository. Tried: Nix fetches a
   submodule from its URL at the committed rev, ignoring the checkout, so it
   needs the same SSH access as option 2 and loses editing in place.
4. Files outside any repository, read impurely: breaks pure evaluation,
   switch-review and the offline installer.

## Decision

Option 2b, private repository `flodet-me/.nix-secrets` (decided by: user),
checked out at `~/.nix-secrets`, same layout as before so the `.sops.yaml`
rules are unchanged. First implemented as 2a; changed to 2b the same day
because an install must work completely offline and some machines may never
reach GitHub (decided by: user; the mechanism: agent). History here is kept, not rewritten; every secret that
was in it and is still valid gets rotated instead (decided by: user).

The mechanics (decided by: agent):

- Modules take one file with `fromSecrets "<path>"` (`flake.nix`), which
  copies only that file into the store: a string into the input would put
  the whole input, other hosts' secrets included, into each closure.
- `sops-sync` keeps reading keys and roles here and writes `.sops.yaml` and
  re-encrypts in the secrets checkout (`--secrets DIR`).
- `secrets-stub/` here: the key names the hosts declare, fake `ENC[...]`
  values, no real recipient (it passes sops-nix's build-time check). CI
  rewrites its lock to the stub; the Check overrides the input with it in a
  jail (no SSH key there) or with `--stub-secrets`.
- `install-host` makes the stick's copy of the input (a tree without
  history) a local repository at the same path, `~/.nix-secrets`, commits it
  and the host's registration there, and locks the config to that commit;
  the new machine gets both, so it rebuilds offline forever. When it has
  network and the YubiKey, `nix-config-register --interactive` (a window at
  every login until it is done, or by hand) keeps the install's commit on the
  branch `install/<host>`, moves `main` onto GitHub's history, re-encrypts and
  commits both repositories, asking before each step; it offers to push, and
  pushes only on the user's `y`. `provision-server` locks to `~/.nix-secrets`' working
  tree for the install and restores `flake.lock` afterwards.
- The weekly `update-flake-lock` names every input but `secrets`.

## Consequences

- A secrets change takes two commits: commit the secrets repository, then
  `nix flake update secrets` here (it locks the local `HEAD`, pushed or
  not); push both. The Check and CI fail on a `flake.lock` that locks the
  input to a `path:`.
- Evaluating never needs the network or the YubiKey, but the locked commit
  must be in the local `~/.nix-secrets`: after pulling `~/.nix-config` on
  another workstation, pull `~/.nix-secrets` too.
- The flake's input names `/home/flodet`, so the secrets checkout must be
  there on every workstation (`host.user` is the same on all).
- Jails and CI never see real ciphertext; what they build differs from the
  hosts only in the secrets files.
- The stub must track the key names the hosts declare, or CI fails.
- The old ciphertext stays in this repository's public history until the
  rotated secrets make it worthless.
