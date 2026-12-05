# The media share on koyomi, mounted on demand.
#
# x-systemd.automount + noauto keep the share out of the boot path: the mount
# unit is only started when something first touches /mnt/koyomi, and nofail
# means a failure there never blocks boot either.
#
{ config, ... }: {
  flake.nixosModules.koyomi-nfs = {
    boot.supportedFilesystems = [ "nfs" ];
    fileSystems."/mnt/koyomi" = {
      device = "${config.private.networking.homelab.koyomi}:/mnt/pool/media";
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
