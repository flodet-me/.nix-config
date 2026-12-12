# shellcheck shell=bash
# Installs one of this flake's hosts (any with a disko layout) onto a blank
# machine: disko -> sops host key -> register it with the YubiKey ->
# nixos-install. See docs/installer.md.
#
# usage: sudo install-host <host> [--disk /dev/XXX]

repo_src="@repo@"
secrets_src="@secrets@" # the flake's input `secrets`, a tree without history
installable="@hosts@"
work=/tmp/nix-config
# Where flake.nix's input `secrets` points (git+file), here and on the new
# machine: the lock made here is valid there unchanged.
secrets_dir=/home/@user@/.nix-secrets

die() {
  echo "error: $*" >&2
  exit 1
}
current="starting" # the step that is running, named when something fails
step() {
  current="$*"
  printf '\n\033[1;34m==> %s\033[0m\n' "$*"
}

# Releases what disko mounted. An active swap file keeps btrfs busy, and the
# live system's shutdown then loops on unmounting /mnt and closing LUKS.
teardown() {
  sync
  swapon --noheadings --show=NAME | grep '^/mnt/' | xargs -r swapoff || true
  umount -R /mnt 2>/dev/null || echo "warning: /mnt still mounted (check: findmnt -R /mnt)" >&2
  if [[ -e /dev/mapper/@luks@ ]]; then
    cryptsetup close @luks@ || echo "warning: could not close LUKS device @luks@" >&2
  fi
  # the data disk (data-disk.nix), if the host has one
  if [[ -e /dev/mapper/@dataLuks@ ]]; then
    cryptsetup close @dataLuks@ || echo "warning: could not close LUKS device @dataLuks@" >&2
  fi
  # the temporary key of the data disk must never outlive the run
  shred -u @dataKeyTmp@ 2>/dev/null || rm -f @dataKeyTmp@
}

# Any failure (or Ctrl-C) after the disk was touched ends here: say where it
# stopped and leave a clean state, so running install-host again just works.
disk_touched=no
finished=no
on_exit() {
  local rc=$?
  [[ $finished == yes || $rc -eq 0 ]] && return
  # a usage error before the first step explained itself already
  [[ $current == starting ]] && return
  echo >&2
  echo "install-host FAILED (exit $rc) during: $current" >&2
  if [[ $disk_touched == yes ]]; then
    echo "The disk of $host is half set up; nothing else was changed." >&2
    echo "Releasing /mnt and the encrypted disk so a new run starts clean." >&2
    echo "Run install-host again (it wipes the disk again). The error is above (Shift+PageUp)." >&2
    teardown || true
  fi
}
trap on_exit EXIT
ask() {
  local reply
  read -r -p "$1 [y/N] " reply
  [[ $reply == [yY]* ]]
}

[[ $EUID -eq 0 ]] || die "run as root: sudo install-host $*"
host="${1:-}"
[[ " $installable " == *" $host "* && -n $host ]] ||
  die "usage: install-host <host> [--disk /dev/XXX]   (hosts on this stick: $installable)"
shift
disk=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --disk)
      disk="${2:-}"
      shift 2
      ;;
    *) die "unknown argument: $1" ;;
  esac
done

# Commits the secrets (a local repository: the stick has no history) and
# locks the copy's input `secrets` to that commit, so the build here and every
# rebuild on the new machine need no network. Run again after the secrets
# changed. nix-config-register later puts GitHub's history under it.
lock_secrets() { # <commit message>
  git -C "$secrets_dir" add -A
  git -C "$secrets_dir" -c user.name=install-host -c user.email="install-host@$host" \
    -c commit.gpgsign=false commit --quiet --allow-empty -m "$1"
  nix flake update secrets --flake "$work"
}

step "Preparing a writable copy of the config in $work and of the secrets in $secrets_dir"
# Only a repository this script made is replaced: on a workstation
# (`nix run .#install-host`) that path is the real secrets repository
[[ ! -e $secrets_dir || -e $secrets_dir/.git/install-host ]] ||
  die "$secrets_dir is not install-host's own repository; run install-host on the installer stick"
# Always fresh: a copy left by an earlier run may carry its --disk edit
rm -rf "$work" "$secrets_dir"
# keeps the executable bits (they are part of the store hashes: losing them
# rebuilds packages from source, offline impossible), writable for the edits
cp -r "$repo_src" "$work"
chmod -R u+w "$work"
# The revision the stick's builds embed (flake.nix: configurationRevision)
echo "@revision@" >"$work/.install-revision"
mkdir -p "$(dirname "$secrets_dir")"
cp -r --no-preserve=mode "$secrets_src" "$secrets_dir"
git init --quiet --initial-branch=main "$secrets_dir"
touch "$secrets_dir/.git/install-host" # the mark the check above looks for
lock_secrets "$host: secrets from the installer stick"
hostcfg="$work/hosts/$host/default.nix"

if [[ -n $disk ]]; then
  [[ -b $disk ]] || die "$disk is not a block device"
  sed -i -E "s|^(\s*device = )\"[^\"]*\";|\1\"$disk\";|" "$hostcfg"
fi
# What disko will really wipe: the evaluated value, not a guess from the source
target=$(nix eval --raw "$work#nixosConfigurations.$host.config.disko.devices.disk.main.device") ||
  die "could not read the disk of $host from its disko layout"
[[ -b $target ]] || die "configured disk $target does not exist here; pick one from lsblk and pass --disk /dev/XXX"

# disko wipes every disk the layout declares (a data disk too), not only the
# system disk, so all of them are shown and must be there
mapfile -t all_disks < <(nix eval --raw "$work#nixosConfigurations.$host.config.disko.devices.disk" \
  --apply 'ds: builtins.concatStringsSep "\n" (map (d: d.device) (builtins.attrValues ds))')
for d in "${all_disks[@]}"; do
  [[ -b $d ]] || die "disk $d of $host does not exist here (plug it in, or remove it from the host's disko layout)"
done

step "Disks of $host that will be erased"
for d in "${all_disks[@]}"; do
  echo "$d -> $(readlink -f "$d")"
  lsblk -o NAME,SIZE,TYPE,TRAN,MODEL,FSTYPE,LABEL "$(readlink -f "$d")"
done
echo
echo "EVERYTHING on ${#all_disks[@]} disk(s) above will be erased."
read -r -p "Type the host name ($host) to continue: " confirm
[[ $confirm == "$host" ]] || die "aborted"

step "Partitioning and formatting (you will be asked for the new LUKS passphrase)"
disk_touched=yes

# A host with a data disk (data-disk.nix) formats it with a random key that is
# stored on the encrypted system disk afterwards; it is needed during disko.
has_data=$(nix eval --raw "$work#nixosConfigurations.$host.config.disko.devices.disk" \
  --apply 'ds: if ds ? data then "yes" else "no"')
if [[ $has_data == yes ]]; then
  (umask 077 && head -c 64 /dev/urandom | base64 -w0 >@dataKeyTmp@)
fi

disko --mode destroy,format,mount --yes-wipe-all-disks --flake "$work#$host"
mountpoint -q /mnt/persist || die "/mnt/persist is not mounted after disko"
if [[ $has_data == yes ]]; then
  # The key is only needed again after boot: it lives on the encrypted system disk
  install -D -m 400 @dataKeyTmp@ "/mnt@dataKey@"
  shred -u @dataKeyTmp@
  echo "Data disk key stored in @dataKey@ on the encrypted system disk."
fi

step "Generating the sops host key"
keyfile=/mnt@sopsKey@
install -d -m 700 "$(dirname "$keyfile")"
if [[ -s $keyfile ]]; then
  echo "keeping existing key $keyfile"
else
  (umask 077 && age-keygen -o "$keyfile" 2>/dev/null)
fi
pubkey=$(age-keygen -y "$keyfile")
echo "public key: $pubkey"
# Always recorded, also if registering fails below: sops-sync can do it later
echo "$pubkey" >"$work/keys/hosts/$host.age"

# What this install adds to the repo: only the host's keys (and the disk, if
# --disk was given). Everything else comes from GitHub's current state, so a
# stick that is older than the repo never overwrites newer secrets.
keep=("keys/hosts/$host.age")
[[ -n $disk ]] && keep+=("hosts/$host/default.nix")
role=$(nix eval --raw "$work#nixosConfigurations.$host.config.host.role")
secure_boot=$(nix eval "$work#nixosConfigurations.$host.config.boot.loader.limine.secureBoot.enable")
hostfp=""
if [[ $role == server ]]; then
  # The workstations pin a server's SSH host key (server-access.nix): made
  # here like provision-server does, so the first login is already verified.
  step "Generating the SSH host key"
  hostkey=/mnt/persist/etc/ssh/ssh_host_ed25519_key
  install -d -m 700 "$(dirname "$hostkey")"
  if [[ -s $hostkey ]]; then
    echo "keeping existing key $hostkey"
  else
    ssh-keygen -q -t ed25519 -N "" -C "root@$host" -f "$hostkey"
  fi
  ssh-keygen -y -f "$hostkey" >"$work/hosts/$host/ssh_host_ed25519_key.pub"
  keep+=("hosts/$host/ssh_host_ed25519_key.pub")
  hostfp=$(ssh-keygen -lf "$work/hosts/$host/ssh_host_ed25519_key.pub" | cut -d' ' -f2)
fi

step "Registering the key (YubiKey)"
registered=no
if ask "Register the new key and re-encrypt the secrets now? Needs the YubiKey plugged in."; then
  install -d -m 700 /root/.gnupg
  echo "disable-ccid" >/root/.gnupg/scdaemon.conf
  gpg --quiet --import "$work/keys/flodet.asc"
  if ! gpg --card-status >/dev/null 2>&1; then
    echo "WARNING: no YubiKey found (gpg --card-status failed), continuing without secrets"
  elif sops-register-host --repo "$work" --secrets "$secrets_dir" --verify-key "$keyfile" "$host" "$pubkey"; then
    registered=yes
    lock_secrets "$host: register sops host key"
  else
    echo "WARNING: registering failed (see above), continuing without secrets"
    # undo the half-done registration
    git -C "$secrets_dir" reset --quiet --hard
    git -C "$secrets_dir" clean --quiet -d --force
  fi
fi

if ask "Pause to restore data into /mnt (e.g. rsync a backup into /mnt/home; a host with a data disk keeps its projects under /mnt/data) from another terminal?"; then
  read -r -p "Press Enter when done. "
fi

# What nix-config-checkout carries into the checkout; written before the
# build, so the copy in ~/.nix-config evaluates to the installed system
printf '%s\n' "${keep[@]}" >"$work/.install-keep"

step "Building the system ($host)"
# Build in the installer's own store, where all inputs and closures from the
# stick already are. (`nixos-install --flake` would evaluate against the empty
# /mnt store and try to download every flake input.)
system=$(nix --extra-experimental-features "nix-command flakes" build --no-link --print-out-paths \
  --option connect-timeout 5 --option fallback true \
  "$work#nixosConfigurations.$host.config.system.build.toplevel")

step "Installing NixOS ($host)"
nixos-install --system "$system" --no-root-passwd --no-channel-copy

step "Putting the config into ~/.nix-config"
home=/mnt/home/@user@
checkout="$home/.nix-config"
# A server: its new keys are fetched from the workstation, whose pinned host
# key is the old one until then (hence the one-time ssh options).
once="-o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=/dev/null -o GlobalKnownHostsFile=/dev/null"
# What registering a key in the two repositories takes (docs/secrets.md)
publish="with network and the YubiKey: cd ~/.nix-config && nix-config-register --interactive (re-encrypts with sops-sync, commits both repositories, offers to push; asks before each step)"
publish_server="sops-sync, commit ~/.nix-secrets, nix flake update secrets, commit ~/.nix-config, push both"
server_how="From your workstation, in ~/.nix-config: scp $once $host:.nix-config/keys/hosts/$host.age keys/hosts/ && scp $once $host:.nix-config/hosts/$host/ssh_host_ed25519_key.pub hosts/$host/ && ssh-keygen -lf hosts/$host/ssh_host_ed25519_key.pub (must be ${hostfp:-the fingerprint above}) && cat keys/hosts/$host.age (must be $pubkey: the files come over a connection nothing verified, and secrets get encrypted to this key); then $publish_server; then deploy (docs/cloud.md)."
# shellcheck disable=SC2088 # the ~ in the messages is meant literally
if [[ -d $checkout/.git ]]; then
  # restored backup with a checkout: put the files there
  (cd "$work" && cp --parents "${keep[@]}" "$checkout/")
  how="In your restored ~/.nix-config (YubiKey plugged in, ~/.nix-secrets cloned): $publish. The window \"Set up this machine\" at the first login runs it for you."
  setup=yes
  [[ $role != server ]] || how="The restored ~/.nix-config has this host's new keys as local changes. $server_how"
elif [[ ! -e $checkout ]]; then
  # becomes a git checkout on the first login (user service nix-config-checkout)
  cp -r "$work" "$checkout"
  # a server never evaluates its copy: the lock as published (and no
  # ~/.nix-secrets there, below)
  [[ $role != server ]] || cp --no-preserve=mode "$repo_src/flake.lock" "$checkout/flake.lock"
  how="Works offline as installed: ~/.nix-config is locked to ~/.nix-secrets. On the first login a window \"Set up this machine\" opens (nix-config-register --interactive): with network it makes ~/.nix-config a checkout of GitHub's main plus this host's key, then with the YubiKey puts ~/.nix-secrets onto GitHub's history, re-encrypts it for $host, commits both repositories and offers to push them. It explains and asks before each step (the PIN is for GitHub and for decrypting). Closed early, a notification \"Set up now\" opens it again; it comes back at every login until it is done."
  setup=yes
  # a server: a read-only checkout on the first boot with network (system
  # service nix-config-checkout, server/nix-config-checkout.nix)
  [[ $role != server ]] || how="On the first boot with network ~/.nix-config becomes a checkout of GitHub's main, with this host's keys as local changes. $server_how"
else
  mkdir -p "$home/install-$host"
  (cd "$work" && cp --parents "${keep[@]}" "$home/install-$host/")
  how="~/.nix-config exists but isn't a git checkout: copy ~/install-$host/* into your checkout, then $publish"
  [[ $role != server ]] || how="~/.nix-config on $host exists but isn't a git checkout: this host's new keys are in ~/install-$host/ there; copy them into your workstation's checkout, then $publish_server; then deploy (docs/cloud.md)."
fi
# The local secrets repository, which ~/.nix-config's lock (or the restored
# one's branch install/<host>) points at. Not on a server: it never
# evaluates, and the repository holds every host's secrets.
if [[ $role != server ]]; then
  if [[ ! -e $home/.nix-secrets ]]; then
    cp -r "$secrets_dir" "$home/.nix-secrets"
    # the user's repository from now on: a later install-host must not replace it
    rm -f "$home/.nix-secrets/.git/install-host"
  elif [[ -d $home/.nix-secrets/.git ]]; then
    # a restored backup: the install's commit as a branch, nothing else changed
    git -c safe.directory='*' -C "$home/.nix-secrets" fetch --quiet "$secrets_dir" "+HEAD:refs/heads/install/$host"
    rm -f "$home/.nix-secrets/.git/install-host" # from a backup of an older install
    how="$how (the installed secrets are the branch install/$host of the restored ~/.nix-secrets)"
  else
    mkdir -p "$home/install-$host"
    cp -r "$secrets_dir" "$home/install-$host/.nix-secrets"
    rm -f "$home/install-$host/.nix-secrets/.git/install-host"
    how="$how (~/.nix-secrets exists but isn't a git repository: the installed one is ~/install-$host/.nix-secrets)"
  fi
fi
# The setup window at every login until it registered this host
# (home/flodet/_shared/components/nix-config-checkout.nix)
if [[ $role != server && ${setup:-} == yes ]]; then
  mkdir -p "$home/.local/state/nix-config"
  touch "$home/.local/state/nix-config/setup-pending"
fi
next="Done. Reboot, remove the stick, log in, plug in the YubiKey.
$how"
if [[ $registered == no ]]; then
  next="$next
Note: the secrets were NOT re-encrypted for $host yet, so they are missing until
that step has run ($publish) and you rebuilt: nixos-rebuild switch --sudo --flake ~/.nix-config#$host"
fi
# The same steps in the new home, to follow after the reboot
# shellcheck disable=SC2088 # the ~ in the messages is meant literally
{
  echo "What to do after installing $host (written by install-host; delete this file when done)"
  echo
  echo "$next"
  echo
  echo "Step by step, and what to do when something goes wrong:"
  echo "~/.nix-config/docs/installer.md, section \"3. First boot\""
  if [[ $secure_boot == true ]]; then
    # The steps themselves, from the guide this install came with
    echo
    echo "Then turn on Secure Boot. From ~/.nix-config/docs/secure-boot.md (what to do"
    echo "when something goes wrong is there too); the first boot after this install is its step 1:"
    sed -n '/^## Turn it on$/,/^## /{/^## /!p}' "$work/docs/secure-boot.md"
  fi
} >"$home/NEXT-STEPS.txt"
# The user's uid/gid: the first normal user (1000) in group users (100)
chown -R 1000:100 "$home" || echo "warning: could not chown $home to the user" >&2

step "Releasing /mnt and the encrypted disk"
teardown
finished=yes

printf '\n%s\n(also in ~/NEXT-STEPS.txt on %s)\n' "$next" "$host"
