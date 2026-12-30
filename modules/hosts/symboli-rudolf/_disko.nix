# The data disks only: a ZFS mirror of the two Samsung 990 EVO Plus. The OS disk
# was partitioned by hand (_hardware-configuration.nix) and must not be added
# here, or disko would consider it its own.
#
# A rebuild only mounts what is described here; it never creates anything. For
# that, disko's format script is run once by hand:
#
#   system.build.formatScript   creates what is missing, erases nothing
#
# A dataset added later needs it again, or a `zfs create`.
let
  dataDisk = id: {
    type = "disk";
    device = "/dev/disk/by-id/nvme-Samsung_SSD_990_EVO_Plus_4TB_${id}";
    # Holds data: a reinstall (disko's destroy mode, nixos-anywhere) must not
    # wipe it
    destroy = false;
    content = {
      type = "gpt";
      partitions.zfs = {
        size = "100%";
        content = {
          type = "zfs";
          pool = "stacks";
        };
      };
    };
  };

  dataset = mountpoint: options: {
    type = "zfs_fs";
    inherit mountpoint;
    options = {
      # Mounted by systemd from here, not by ZFS itself
      mountpoint = "legacy";
    }
    // options;
    mountOptions = [
      # Without the pool the machine still boots and can be reached; only the
      # services that need the folder don't start
      "nofail"
      # nofail also drops the ordering that has the folders in it created after
      # the mount
      "x-systemd.before=systemd-tmpfiles-setup.service"
    ];
  };
in
{
  disko.devices = {
    disk.stacks-a = dataDisk "S7U9NJ0Y701780B";
    disk.stacks-b = dataDisk "S7U9NJ0Y704569P";

    zpool.stacks = {
      type = "zpool";
      mode = "mirror";
      options.ashift = "12";
      rootFsOptions = {
        mountpoint = "none";
        compression = "lz4";
        atime = "off";
        xattr = "sa";
        acltype = "posixacl";
      };
      datasets = {
        sillytavern = dataset "/var/lib/SillyTavern" { };
        # Few big files. Reading a model fills the normal page cache; without
        # primarycache=metadata ZFS would keep a second copy in RAM.
        models = dataset "/mnt/stacks/models" {
          recordsize = "1M";
          primarycache = "metadata";
        };
      };
    };
  };
}
