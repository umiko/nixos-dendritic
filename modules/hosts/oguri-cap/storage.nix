# oguri-cap's data pools and what serves them.
#
#   pool    8 HDDs on the onboard SATA controller, created by TrueNAS (as koyomi).
#           Encrypted (one encryption root: `pool`, hex key). TrueNAS imported
#           it with altroot /mnt, which is not stored in the pool, so here it
#           mounts at /pool and /pool/media.
#   stacks  Mirror of the two SN850X, created on Proxmox. Holds app state,
#           mounts at /mnt/stacks.
#           stacks/models has no snapshots: models can be downloaded again.
#
# Neither pool may get `zpool upgrade` while going back to TrueNAS/Proxmox is
# still an option: both run ZFS 2.4.4 there.
{
  flake.nixosModules.host-module-oguri-cap =
    { config, pkgs, ... }:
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

      # Wake all of pool's drives as soon as one of them gets a request. They
      # spin down when idle (nothing in this config does that, so presumably
      # the drives' own timer). ZFS finds data step by step, and each step may
      # be on another sleeping drive, so they would spin up one after the
      # other.
      # Reading the counters in /sys doesn't touch the drives, so this never
      # keeps them awake. The drive list is read once, at start: restart this
      # after replacing a drive.
      systemd.services.wake-pool-drives = {
        description = "Spin up all drives of ZFS pool \"pool\" together";
        after = [ "zfs-import-pool.service" ];
        requires = [ "zfs-import-pool.service" ];
        wantedBy = [ "multi-user.target" ];
        path = [ config.boot.zfs.package ];
        serviceConfig.Restart = "on-failure";
        script = ''
          mapfile -t drives < <(zpool status -LP pool | grep -oE '/dev/sd[a-z]+' | sort -u)
          if [ "''${#drives[@]}" -eq 0 ]; then
            echo "found no drives in pool" >&2
            exit 1
          fi

          # Includes requests still waiting for a drive to spin up
          counters() {
            local drive line
            now=
            for drive in "''${drives[@]}"; do
              read -r line < "/sys/block/''${drive#/dev/}/stat"
              now+="$line|"
            done
          }

          counters
          before=$now
          last_active=$SECONDS
          while sleep 1; do
            counters
            if [ "$now" = "$before" ]; then
              continue
            fi
            before=$now
            # After a minute without requests they may be asleep. If they
            # aren't, one tiny read each costs next to nothing.
            if [ $((SECONDS - last_active)) -gt 60 ]; then
              start=$SECONDS
              for drive in "''${drives[@]}"; do
                # Random place and direct, so that no cache can answer
                dd if="$drive" of=/dev/null bs=4096 count=1 skip="$SRANDOM" iflag=direct status=none &
              done
              wait
              if [ $((SECONDS - start)) -gt 2 ]; then
                echo "drives were asleep, all awake after $((SECONDS - start)) s"
              fi
            fi
            last_active=$SECONDS
          done
        '';
      };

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

      nfsExports = [
        "/pool/media"
        "/mnt/stacks/models"
      ];
    };
}
