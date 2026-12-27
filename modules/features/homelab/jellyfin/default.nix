# Jellyfin media server, serving the libraries under /pool/media/library.
#
# Web UI on http://<host>:8096, open on the LAN as well as over Tailscale
# (tailscale0 is trusted anyway). Plain HTTP: on the LAN, passwords and tokens
# travel unencrypted.
#
# State is the one carried over from the old Docker container on Proxmox
# (osaka, /mnt/stacks/osaka/jellyfin, copied on 2026-12-22). That container
# saw its state as /config and /cache and the media as /data, and those paths
# are stored in its XML configs and in the database: every library item is
# keyed by a path under /data, so changing it would orphan the watch history.
# Instead of rewriting them, the service gets the same three paths bind-
# mounted into its own mount namespace. /data is /pool/media/library (the
# libraries moved there on 2026-12-26, keeping the paths under /data).
#
# Its only access to the pool: ACL entries for its group (13001) on
# /pool/media/library and pass-through on /pool/media (oguri-cap note in
# Obsidian),
# not the nfs-access group. Read-only also on /pool/media/library/imports:
# files imported from there are hardlinks and keep the ACL they got there.
#
# The uid/gid is pinned to 13001, so a restored
# copy of the state can be chowned before the user exists on a new machine.
{ config, ... }:
let
  stateRoot = "/mnt/stacks/jellyfin";
  library = "/pool/media/library";
in
{
  flake.nixosModules.jellyfin =
    { lib, pkgs, ... }:
    {
      key = "jellyfin";
      imports = [ config.flake.nixosModules.sandbox ];

      services.jellyfin = {
        enable = true;
        # openFirewall would also open 8920 (HTTPS, off) and 1900/udp (DLNA,
        # gone from Jellyfin since 10.9); nothing listens there. Opened below
        # instead: the web UI/API and client discovery only.
        openFirewall = false;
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
          "render"
          "video"
        ];
      };
      users.groups.jellyfin.gid = 13001;

      networking.firewall = {
        allowedTCPPorts = [ 8096 ];
        # Lets apps and TVs on the LAN find the server.
        allowedUDPPorts = [ 7359 ];
      };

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
        # against empty mountpoints before the datasets are mounted. (No unit
        # in a container, where the host orders the container instead.)
        after = [ "zfs-mount.service" ];
        wants = [ "zfs-mount.service" ];

        # The common sandbox (modules/features/homelab/sandbox); most of it
        # nixpkgs' module already sets. Below: what's specific to Jellyfin.
        sandbox = true;
        serviceConfig = {
          BindPaths = [
            "${stateRoot}/config:/config"
            "${stateRoot}/cache:/cache"
            "${library}:/data"
            # The only device it needs (QSV/VA-API/OpenCL), and the only one
            # PrivateDevices below leaves it.
            "/dev/dri/renderD128"
          ];

          # Tighter than the nixpkgs module; check with
          # `systemd-analyze security jellyfin`.
          #
          # Read-only everywhere except its state and the media. The media
          # stays writable: the libraries save downloaded subtitles next to the
          # video files (SaveSubtitlesWithMedia).
          ProtectSystem = lib.mkForce "strict";
          ReadWritePaths = [
            stateRoot
            library
          ];
          # Hides /dev except pseudo devices; the render node is bound in
          # above, and the module's DeviceAllow still limits what it may open.
          PrivateDevices = lib.mkForce true;
          # The database holds password hashes and every device's access
          # token; nobody else on the host needs to read it. Media folders are
          # unaffected: their default ACL replaces the umask there, so new
          # subtitles stay readable for nfs-access (and you over NFS).
          UMask = lib.mkForce "0077";

          # Nothing outside the store may be executed (or mapped executable),
          # so a file dropped into the state dir, the media or /tmp can't be
          # run. Jellyfin and ffmpeg live in the store; plugins are .NET
          # assemblies loaded from the state dir, not executed.
          # noexec on "/" doesn't reach other mounts: the ZFS datasets and the
          # bind mounts above are listed too ("/" and /tmp come from the
          # common sandbox).
          NoExecPaths = [
            stateRoot
            library
            "/config"
            "/cache"
            "/data"
            "/dev/dri/renderD128"
          ];

          # Not added: SystemCallFilter = [ "~@resources" ]. .NET needs
          # sched_setaffinity from that group to start at all ("Failed to
          # create CoreCLR, HRESULT: 0x8007054F"), and others in it (e.g.
          # setpriority) would only fail later, mid-transcode. Not worth the
          # 0.2 it scores.
        };
      };
    };
}
