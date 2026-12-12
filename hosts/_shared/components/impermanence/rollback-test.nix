# checks.impermanence-rollback: the initrd's rollback script (rollback.sh) on
# a btrfs image laid out like disko.nix's: a new empty root, persist and home
# untouched, the old root (with a nested subvolume) under old_roots, an old
# root past retention deleted with its nested subvolume, two runs in a row
# kept apart.
{
  name = "impermanence-rollback";
  nodes.machine =
    { pkgs, ... }:
    {
      environment.systemPackages = [ pkgs.btrfs-progs ];
      virtualisation.emptyDiskImages = [ 1024 ];
    };
  testScript = ''
    machine.wait_for_unit("multi-user.target")
    dev = "/dev/vdb"
    machine.succeed(f"""
      set -e
      mkfs.btrfs -q {dev}
      mkdir -p /top && mount -t btrfs -o subvol=/ {dev} /top
      for s in root persist home nix; do btrfs subvolume create /top/$s; done
      echo state > /top/root/ephemeral
      btrfs subvolume create /top/root/nested
      echo kept > /top/persist/kept
      echo mine > /top/home/mine
      mkdir /top/old_roots
      btrfs subvolume create /top/old_roots/ancient
      btrfs subvolume create /top/old_roots/ancient/nested
      touch -d '40 days ago' /top/old_roots/ancient
      btrfs subvolume create /top/old_roots/recent
      touch -d '10 days ago' /top/old_roots/recent
      umount /top
    """)
    rollback = f"ROOT_DEVICE={dev} RETENTION_DAYS=30 bash -o errexit -o nounset -o pipefail ${./rollback.sh}"
    machine.succeed(rollback)
    machine.succeed(f"mount -t btrfs -o subvol=/ {dev} /top")
    machine.succeed("test -z \"$(ls -A /top/root)\"")
    machine.succeed("grep -qx kept /top/persist/kept && grep -qx mine /top/home/mine")
    old = machine.succeed("ls /top/old_roots").split()
    assert len(old) == 2 and "recent" in old, old
    moved = next(o for o in old if o != "recent")
    machine.succeed(f"grep -qx state /top/old_roots/{moved}/ephemeral && test -d /top/old_roots/{moved}/nested")
    machine.succeed("test ! -e /top/old_roots/ancient")
    subvols = machine.succeed("btrfs subvolume list /top")
    assert "ancient" not in subvols, subvols
    machine.succeed("umount /top")
    # unmounted again; twice in a row (likely in one second): two more old roots, neither nested in the other
    machine.succeed(f"{rollback} && {rollback}")
    machine.succeed("! mountpoint -q /btrfs_tmp")
    machine.succeed(f"mount -t btrfs -o subvol=/ {dev} /top")
    old = machine.succeed("ls /top/old_roots").split()
    assert len(old) == 4, old
    machine.succeed("test -z \"$(ls -A /top/root)\"")
  '';
}
