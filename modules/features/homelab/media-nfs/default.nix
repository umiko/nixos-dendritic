# The media share on oguri-cap, mounted on demand at /mnt/media.
#
# autofs mounts it when something first touches /mnt/media and unmounts it
# after 10 minutes without use, so an outage while it sits idle is invisible
# instead of something to recover from. Nothing in the boot path waits for it.
#
# The map lists oguri-cap twice:
#   oguri-cap.arpa  the router's DNS name for oguri-cap's DHCP lease, so the LAN
#   oguri-cap       the bare name, which resolves over Tailscale's MagicDNS
#                   while Tailscale is up
# autofs probes both on every mount and uses the closest one that answers. It
# counts point-to-point links like tailscale0 as farther away than a LAN
# address, so at home it always picks the LAN, and away from home (where
# oguri-cap.arpa doesn't resolve) it falls back to Tailscale. The choice is
# made per mount: a mount made over Tailscale stays on it until it is idle and
# unmounted. Hosts without Tailscale, or with Mullvad connected (it blocks
# Tailscale, see docs/tailscale.md), only get the LAN.
#
# nfs4, so autofs probes the NFS port directly. oguri-cap only opens 2049, and
# an NFSv3-style probe through rpcbind would time out.
{ config, ... }:
let
  mediaNfs = config.flake.nixosModules.media-nfs;
in
{
  # VM test of the Tailscale fallback, see _test.nix:
  #   nix build .#checks.x86_64-linux.media-nfs -L
  perSystem =
    { pkgs, ... }:
    {
      checks.media-nfs = pkgs.testers.runNixOSTest (import ./_test.nix { inherit mediaNfs; });
    };

  flake.nixosModules.media-nfs =
    { pkgs, ... }:
    let
      mediaMap = pkgs.writeText "auto.media" ''
        /mnt/media -fstype=nfs4,rw oguri-cap.arpa,oguri-cap:/pool/media
      '';
    in
    {
      key = "media-nfs";
      # The share only grants access through this group.
      imports = [ config.flake.nixosModules.group-nfs-access ];
      boot.supportedFilesystems = [ "nfs" ];

      services.autofs = {
        enable = true;
        # Seconds without use before unmounting
        timeout = 600;
        # A direct map: /mnt/media itself is the mount point
        autoMaster = ''
          /- file:${mediaMap}
        '';
      };
    };
}
