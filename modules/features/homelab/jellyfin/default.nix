# Jellyfin media server, serving the libraries under /pool/media.
#
# Web UI on http://<host>:8096. openFirewall also opens 8920 (HTTPS) and the
# UDP discovery ports (1900, 7359) so TVs and apps on the LAN find it; over
# Tailscale everything is reachable anyway (tailscale0 is trusted).
#
# State is the one carried over from the old Docker container on Proxmox
# (osaka, /mnt/stacks/osaka/jellyfin, copied on 2026-12-22). That container
# saw its state as /config and /cache and the media as /data, and those paths
# are stored in its XML configs and in the database: every library item is
# keyed by a path under /data, so changing it would orphan the watch history.
# Instead of rewriting them, the service gets the same three paths bind-
# mounted into its own mount namespace.
#
# The uid/gid is pinned to 13001, so a restored
# copy of the state can be chowned before the user exists on a new machine.
{ config, ... }:
let
  stateRoot = "/mnt/stacks/jellyfin";
in
{
  flake.nixosModules.jellyfin =
    { pkgs, ... }:
    {
      key = "jellyfin";
      # The media files are only accessible through this group (ACL on
      # /pool/media).
      imports = [ config.flake.nixosModules.group-nfs-access ];

      services.jellyfin = {
        enable = true;
        openFirewall = true;
        # Same layout the container used: --datadir /config, --cachedir
        # /cache; configDir and logDir default to <dataDir>/config and /log.
        dataDir = "${stateRoot}/config";
        cacheDir = "${stateRoot}/cache";

        # QSV on the Intel Arc (xe driver). Mostly here for the DeviceAllow
        # it adds to the unit: the transcoding settings themselves live in
        # the carried-over encoding.xml, which the module leaves alone as long
        # as forceEncodingConfig stays off.
        hardwareAcceleration = {
          enable = true;
          type = "qsv";
          device = "/dev/dri/renderD128";
        };
      };

      users.users.jellyfin = {
        uid = 13001;
        extraGroups = [
          "nfs-access"
          "render"
          "video"
        ];
      };
      users.groups.jellyfin.gid = 13001;

      # Userspace drivers for QSV/VA-API on Intel Arc, plus OpenCL: Jellyfin
      # always sets up an OpenCL device for HDR tone mapping, and without one
      # every such transcode dies with FFmpeg exit code 237 (-ENODEV).
      hardware.graphics = {
        enable = true;
        extraPackages = with pkgs; [
          intel-media-driver
          vpl-gpu-rt
          intel-compute-runtime
        ];
      };

      systemd.services.jellyfin = {
        # Media and state live on ZFS (pool is encrypted); don't start
        # against empty mountpoints before the datasets are mounted.
        after = [ "zfs-mount.service" ];
        requires = [ "zfs-mount.service" ];
        serviceConfig.BindPaths = [
          "${stateRoot}/config:/config"
          "${stateRoot}/cache:/cache"
          "/pool/media:/data"
        ];
      };
    };
}
