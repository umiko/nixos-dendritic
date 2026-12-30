# oguri-cap's data pools and what serves them.
#
#   pool    8 HDDs on the onboard SATA controller, created by TrueNAS (as koyomi).
#           Encrypted (one encryption root: `pool`, hex key). TrueNAS imported
#           it with altroot /mnt, which is not stored in the pool, so here it
#           mounts at /pool and /pool/media.
#   stacks  Mirror of the two SN850X, created on Proxmox. Holds app state,
#           mounts at /mnt/stacks.
#
# Neither pool may get `zpool upgrade` while going back to TrueNAS/Proxmox is
# still an option: both run ZFS 2.4.4 there.
{ config, ... }:
let
  # Bound out here: inside the NixOS module below, `config` is the NixOS one.
  private = config.private;
in
{
  flake.nixosModules.host-module-oguri-cap =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      boot.supportedFilesystems.zfs = true;
      # ZFS refuses to import a pool last used by a host with a different
      # hostid without -f. Random, and must never change.
      networking.hostId = "0a33111c";
      boot.zfs.extraPools = [
        "pool"
        "stacks"
      ];

      # pool's keylocation is "prompt" (set by TrueNAS). Left to itself the
      # import service would wait at boot for someone to type the key in, which
      # nobody can on a headless box. The key is loaded from sops below instead,
      # without changing keylocation in the pool, so TrueNAS can still unlock
      # it the way it always did.
      boot.zfs.requestEncryptionCredentials = false;

      sops.secrets.zfs-pool-key = { };

      systemd.services.zfs-load-key-pool = {
        description = "Load the encryption key for ZFS pool \"pool\"";
        after = [ "zfs-import-pool.service" ];
        requires = [ "zfs-import-pool.service" ];
        before = [ "zfs-mount.service" ];
        wantedBy = [ "zfs-mount.service" ];
        unitConfig.DefaultDependencies = false;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          if [ "$(${pkgs.zfs}/bin/zfs get -H -o value keystatus pool)" != available ]; then
            ${pkgs.zfs}/bin/zfs load-key -L file://${config.sops.secrets.zfs-pool-key.path} pool
          fi
        '';
      };

      # Cap ZFS's read cache at 32 GiB. By default it may take nearly all RAM
      # (seen: 51 of 62 GiB), and it doesn't always shrink fast enough when a
      # program suddenly needs many GiB, as ComfyUI does when loading a model.
      boot.extraModprobeConfig = "options zfs zfs_arc_max=${toString (32 * 1024 * 1024 * 1024)}";

      services.zfs.autoScrub.enable = true;
      services.zfs.trim.enable = true;

      # Snapshots, to undo mistakes and bad updates. Not a backup: they are on
      # the same disks. A deleted file keeps its space until the last snapshot
      # with it is gone. Snapshots made by hand are left alone.
      services.sanoid = {
        enable = true;
        datasets = {
          # App state: databases, configs
          stacks = {
            autosnap = true;
            autoprune = true;
            hourly = 24;
            daily = 30;
            monthly = 6;
            yearly = 0;
          };
          # Films and shows, but also the Immich photos, which share the
          # dataset. Only a week, so that deleting films frees space soon.
          "pool/media" = {
            autosnap = true;
            autoprune = true;
            hourly = 0;
            daily = 7;
            monthly = 0;
            yearly = 0;
          };
        };
      };

      # Logs failing drives to the journal. No notifications yet.
      services.smartd.enable = true;

      # Leave the Proxmox disk's LVM (VG `pve`) inactive, so the rollback
      # system stays untouched. Seen on 2026-12-21: boot auto-activated
      # pve/root and pve/swap, and lvm-activate-pve.service failed on
      # pve/data (thin pool, dm-thin-pool not loaded). Nothing here uses LVM.
      # The activation ran in the initrd (1.6 s into boot), which has its own
      # LVM and ignores /etc/lvm, so the lvm.conf line alone didn't stop it:
      # the initrd gets no LVM (root is a plain ext4 partition), and the
      # empty list stops auto-activation after boot. `vgchange -ay pve`
      # still works by hand.
      boot.initrd.services.lvm.enable = false;
      environment.etc."lvm/lvm.conf".text = "activation/auto_activation_volume_list = [ ]";

      # NFS with sec=sys trusts the uid a client claims, so only the machines
      # that mount the share are listed, and root_squash keeps their root from
      # bypassing the ACLs. By IP, not by router DNS name: on 2026-12-21
      # exportfs ran before DNS worked at boot, logged "Failed to resolve
      # gold-ship.arpa" and dropped the entry. A name could also vanish when
      # the lease expires while the machine is off.
      services.nfs.server =
        let
          options = "rw,sync,no_subtree_check,root_squash";
          clients = [
            private.networking.hosts.gold-ship
            # Mounts over Tailscale (see the media-nfs module)
            private.networking.tailnet.tokai-teio.ipv4
            private.networking.tailnet.tokai-teio.ipv6
          ];
        in
        {
          enable = true;
          exports = ''
            /pool/media ${lib.concatMapStringsSep " " (c: "${c}(${options})") clients}
          '';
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

      # The export lives on an encrypted dataset; don't serve an empty
      # mountpoint before the key is loaded and the dataset mounted.
      systemd.services.nfs-server.after = [ "zfs-mount.service" ];
      networking.firewall.allowedTCPPorts = [ 2049 ];
    };
}
