# Serves folders over NFS to the desktops: `nfsExports` lists the paths. The
# clients mount them with media-nfs and models-nfs.
#
# NFS with sec=sys trusts the uid a client claims, so only the machines that
# mount a share are listed, and root_squash keeps their root from bypassing
# permissions. By IP, not by router DNS name: on 2026-12-21 exportfs ran before
# DNS worked at boot, logged "Failed to resolve gold-ship.arpa" and dropped the
# entry. A name could also vanish when the lease expires while the machine is
# off.
top@{ ... }:
{
  flake.nixosModules.nfs-server =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      key = "nfs-server";

      options.nfsExports = lib.mkOption {
        type = lib.types.listOf lib.types.path;
        default = [ ];
        description = "Folders the desktops may mount, read-write.";
      };

      config = {
        services.nfs.server =
          let
            inherit (top.config.private.networking) hosts tailnet;
            clients = [
              hosts.gold-ship
              # Mounts over Tailscale
              tailnet.tokai-teio.ipv4
              tailnet.tokai-teio.ipv6
            ];
            clientList = lib.concatMapStringsSep " " (c: "${c}(rw,sync,no_subtree_check,root_squash)") clients;
          in
          {
            enable = true;
            exports = lib.concatMapStrings (path: "${path} ${clientList}\n") config.nfsExports;
          };

        # NFSv4 only: it needs nothing but port 2049. mountd still has to run,
        # the kernel asks it who may mount, but it doesn't need to listen; with
        # vers3 off alone it kept port 20048 open (seen in a VM, 2026-12-28).
        services.nfs.settings.nfsd.vers3 = false;
        services.rpcbind.enable = lib.mkForce false;
        systemd.services.rpc-statd.enable = false;
        systemd.services.rpc-statd-notify.enable = false;
        systemd.services.nfs-mountd.serviceConfig.ExecStart = [
          ""
          "${pkgs.nfs-utils}/bin/rpc.mountd --no-tcp --no-udp"
        ];
        networking.firewall.allowedTCPPorts = [ 2049 ];

        # Don't serve an empty mountpoint: wait for datasets that ZFS mounts
        # itself, and for those in fileSystems
        systemd.services.nfs-server = {
          after = [ "zfs-mount.service" ];
          unitConfig.RequiresMountsFor = config.nfsExports;
        };
      };
    };
}
