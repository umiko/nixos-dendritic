# The media share on oguri-cap.
#
# media-nfs: mounted on demand at /mnt/media over the LAN.
# media-nfs-remote: the same share at /mnt/media-remote over Tailscale, for
# away from home. Also mounted on demand, so opening the folder (in Dolphin,
# say) mounts it.
#
# x-systemd.automount + noauto keep both out of the boot path: a mount unit is
# only started when something first touches its folder, and nofail means a
# failure there never blocks boot either. After 10 minutes without use it is
# unmounted again, so an outage while it sits idle is invisible instead of
# something to recover from.
{ config, ... }:
let
  automountOptions = [
    "x-systemd.automount"
    # Unmount once nothing has used the share for 10 minutes
    "x-systemd.idle-timeout=600"
    "noauto"
    "nofail"
    "_netdev"
  ];
in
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
      options = automountOptions ++ [ "x-systemd.mount-timeout=10s" ];
    };
  };

  # Needs Tailscale up. The Mullvad app blocks Tailscale, so disconnect it
  # first (see the Tailscale note in Obsidian). Opening the folder without Tailscale fails
  # after the mount timeout.
  flake.nixosModules.media-nfs-remote = {
    key = "media-nfs-remote";
    imports = [ config.flake.nixosModules.media-nfs ];

    fileSystems."/mnt/media-remote" = {
      # The bare name, resolved by Tailscale's MagicDNS
      device = "oguri-cap:/pool/media";
      fsType = "nfs";
      options = automountOptions ++ [
        "x-systemd.mount-timeout=15s"
        # oguri-cap only opens the NFSv4 port
        "nfsvers=4"
      ];
    };
  };
}
