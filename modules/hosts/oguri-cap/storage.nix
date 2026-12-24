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

      services.zfs.autoScrub.enable = true;
      services.zfs.trim.enable = true;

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

      # Same export TrueNAS had (its maproot root = no_root_squash), minus
      # the Proxmox host itself, which is this machine now. gold-ship sits
      # outside the homelab subnet and is allowed by IP, not by its router DNS
      # name: on 2026-12-21 exportfs ran before DNS worked at boot, logged
      # "Failed to resolve gold-ship.arpa" and dropped the entry. A name
      # could also vanish when gold-ship's lease expires while it's off.
      #
      # The tailnet's ranges are for clients away from home, which mount over
      # Tailscale (see the media-nfs module). Any machine on the tailnet can
      # mount, with the same rights as on the LAN; limit that with Tailscale
      # ACLs if the tailnet ever holds machines that shouldn't.
      services.nfs.server =
        let
          options = "rw,sync,no_subtree_check,no_root_squash";
          clients = [
            private.networking.homelab.subnet
            private.networking.hosts.gold-ship
            # Tailscale's IPv4 and IPv6 ranges
            "100.64.0.0/10"
            "fd7a:115c:a1e0::/48"
          ];
        in
        {
          enable = true;
          exports = ''
            /pool/media ${lib.concatMapStringsSep " " (c: "${c}(${options})") clients}
          '';
        };
      # The export lives on an encrypted dataset; don't serve an empty
      # mountpoint before the key is loaded and the dataset mounted.
      systemd.services.nfs-server.after = [ "zfs-mount.service" ];
      # NFSv4 only needs this one port. NFSv3 clients would also need
      # rpcbind, mountd and statd.
      networking.firewall.allowedTCPPorts = [ 2049 ];
    };
}
