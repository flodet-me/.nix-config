# shellcheck shell=bash
# The initrd's rollback (default.nix): moves the root subvolume to
# old_roots/<its mtime>-<pid>, creates an empty root, deletes old roots not
# touched for RETENTION_DAYS (with the subvolumes nested in them). The new
# root comes before anything that may fail. Mounts the btrfs top level at
# /btrfs_tmp and unmounts it again. Tested by rollback-test.nix.
# env: ROOT_DEVICE (the btrfs device), RETENTION_DAYS
# exit: non-zero if the root could not be replaced; a failed delete only warns.

mkdir -p /btrfs_tmp
mount -t btrfs -o subvol=/ "$ROOT_DEVICE" /btrfs_tmp

delete_subvolume_recursively() {
  IFS=$'\n'
  for i in $(btrfs subvolume list -o "$1" | cut -f 9- -d ' '); do
    delete_subvolume_recursively "/btrfs_tmp/$i"
  done
  btrfs subvolume delete "$1"
}

if [[ -e /btrfs_tmp/root ]]; then
  mkdir -p /btrfs_tmp/old_roots
  timestamp=$(date --date="@$(stat -c %Y /btrfs_tmp/root)" "+%Y-%m-%d_%H:%M:%S")
  # -$$ keeps two roots of the same second apart (mv would nest otherwise)
  mv /btrfs_tmp/root "/btrfs_tmp/old_roots/$timestamp-$$"
fi

# The new root comes first: nothing below may keep the system from booting
btrfs subvolume create /btrfs_tmp/root

# Retention counts from now: the directory's time is still its boot time,
# which is older than the cutoff after a long uptime.
if [[ -n ${timestamp:-} ]]; then
  touch "/btrfs_tmp/old_roots/$timestamp-$$" || echo "could not touch the old root" >&2
fi

cutoff=$(($(date +%s) - RETENTION_DAYS * 24 * 60 * 60))
for old in /btrfs_tmp/old_roots/*; do
  [[ -e "$old" ]] || continue
  if (($(stat -c %Y "$old") < cutoff)); then
    delete_subvolume_recursively "$old" || echo "could not delete $old" >&2
  fi
done
umount /btrfs_tmp
