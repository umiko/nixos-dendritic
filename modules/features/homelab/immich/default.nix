# Immich photo library on http://<host>:2283 (LAN and Tailscale). Runs on the
# host when imported; immich-container runs it in a container instead.
#
# Migrated from Docker: media stays in /pool/media/immich, the database comes
# from Immich's own dump in backups/, restored as the postgres superuser (the
# immich user can't create earthdistance). Immich rewrites the old /data paths
# itself on start.
{ config, ... }:
let
  flakeModules = config.flake.nixosModules;
in
{
  flake.nixosModules.immich =
    { lib, pkgs, ... }:
    let
      mediaLocation = "/pool/media/immich";
      renderNode = "/dev/dri/renderD128";
    in
    {
      key = "immich";
      imports = with flakeModules; [
        postgresql
        sandbox
      ];

      networking.firewall.allowedTCPPorts = [ 2283 ];

      services.immich = {
        enable = true;
        inherit mediaLocation;
        host = "0.0.0.0";
        port = 2283;
        # Transcoding (QSV/VA-API) and machine learning (OpenVINO) on the Arc
        accelerationDevices = [ renderNode ];
        machine-learning.enable = true;
        # settings stays null: they live in the database
      };

      # Not in nfs-access: it owns /pool/media/immich and has its own ACL
      # entries there (oguri-cap note in Obsidian), nothing else on the pool
      users.users.immich.uid = 13003;
      users.groups.immich.gid = 13003;

      # The module chmods the media folder to 0700, which would cut off the
      # nfs-access ACL (and with it your access over NFS)
      systemd.tmpfiles.settings.immich = lib.mkForce { };

      hardware.graphics = {
        enable = true;
        extraPackages = with pkgs; [
          intel-media-driver
          vpl-gpu-rt
          intel-compute-runtime
        ];
      };

      # Both units: the common sandbox, plus the render node ("-": optional,
      # CPU without it) and their writable paths kept noexec.
      # No MemoryDenyWriteExecute: Node's and OpenVINO's JIT need it.
      systemd.services.immich-server = {
        # The media is on ZFS, mounted by zfs-mount.service (no unit in a
        # container, where the host orders the container instead)
        after = [ "zfs-mount.service" ];
        wants = [ "zfs-mount.service" ];

        sandbox = true;
        serviceConfig = {
          # The module turns it off for accelerationDevices
          PrivateDevices = lib.mkForce true;
          # Of the pool, only its own folder: the rest of /pool/media is
          # hidden under an empty tmpfs
          TemporaryFileSystem = [ "/pool/media:ro,noexec" ];
          BindPaths = [
            "-${renderNode}"
            mediaLocation
          ];
          ReadWritePaths = [ mediaLocation ];
          NoExecPaths = [
            "-${renderNode}"
            "-${mediaLocation}"
            "-/var/lib/immich"
            "-/var/cache/immich"
            "-/run/immich"
          ];
        };
      };

      systemd.services.immich-machine-learning = {
        sandbox = true;
        serviceConfig = {
          PrivateDevices = lib.mkForce true;
          # It never touches the media
          TemporaryFileSystem = [ "/pool/media:ro,noexec" ];
          BindPaths = [ "-${renderNode}" ];
          NoExecPaths = [
            "-${renderNode}"
            "-/var/lib/immich"
            "-/var/cache/immich"
            "-/run/immich"
          ];
        };
      };
    };
}
