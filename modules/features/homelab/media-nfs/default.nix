# The media share on oguri-cap, mounted on demand at /mnt/media.
#
# x-systemd.automount + noauto keep the share out of the boot path: the mount
# unit is only started when something first touches /mnt/media, and nofail
# means a failure there never blocks boot either.
#
{ config, ... }:
{
  flake.nixosModules.media-nfs = {
    key = "media-nfs";
    # The share only grants access through this group.
    imports = [ config.flake.nixosModules.group-nfs-access ];
    boot.supportedFilesystems = [ "nfs" ];
    fileSystems."/mnt/media" = {
      # oguri-cap.arpa is the router's DNS name for oguri-cap's DHCP lease.
      device = "oguri-cap.arpa:/pool/media";
      fsType = "nfs";
      options = [
        "x-systemd.automount"
        "x-systemd.mount-timeout=10s"
        # Unmount once nothing has used the share for 10 minutes, so an outage
        # while it sits idle is invisible instead of something to recover from.
        "x-systemd.idle-timeout=600"
        "noauto"
        "nofail"
        "_netdev"
      ];
    };
  };
}
