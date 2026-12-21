# The OS disk only. The data pools (pool, stacks) already exist and are
# imported in storage.nix; disko must never be pointed at their disks.
{
  disko.devices.disk.os = {
    type = "disk";
    # By id, so the install can only ever touch this exact drive and not the
    # other 990 PRO that holds the old Proxmox install.
    device = "/dev/disk/by-id/nvme-Samsung_SSD_990_PRO_2TB_S7DNNU0X417778F";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        swap = {
          size = "16G";
          content.type = "swap";
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };
}
