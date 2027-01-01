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
      #
      # Each wake-up also logs what ZFS read and wrote around that time:
      #   journalctl -u wake-pool-drives
      # To find the file behind an object number (it is the inode number):
      #   find /pool/media -xdev -inum <object>
      # If nothing is listed, the request probably bypassed ZFS (e.g. smartd).
      systemd.services.wake-pool-drives = {
        description = "Spin up all drives of ZFS pool \"pool\" together";
        after = [ "zfs-import-pool.service" ];
        requires = [ "zfs-import-pool.service" ];
        wantedBy = [ "multi-user.target" ];
        path = [
          config.boot.zfs.package
          pkgs.gawk
        ];
        serviceConfig.Restart = "on-failure";
        script = ''
          mapfile -t drives < <(zpool status -LP pool | grep -oE '/dev/sd[a-z]+' | sort -u)
          if [ "''${#drives[@]}" -eq 0 ]; then
            echo "found no drives in pool" >&2
            exit 1
          fi

          # Have ZFS remember the last reads that its cache couldn't answer
          echo 10000 > /sys/module/zfs/parameters/zfs_read_history

          # Log what ZFS did since $1 (seconds of uptime)
          log_cause() {
            local reads txgs
            # Copied before `zfs list` adds reads of its own
            reads=$(< /proc/spl/kstat/zfs/pool/reads)
            txgs=$(< /proc/spl/kstat/zfs/pool/txgs)

            gawk -v since="$1" -v boot="$(($(date +%s) - $(cut -d. -f1 /proc/uptime)))" '
              function at(s) { return strftime("%T", boot + s) }
              FILENAME == ARGV[1] { dataset[$1] = $2; next }
              $1 !~ /^[0-9]+$/ { next }

              # UID start objset object level blkid aflags [origin] pid process
              # origin is empty, and process can contain spaces
              FILENAME == ARGV[2] {
                if ($2 / 1e9 < since) next
                process = $0
                sub(/^ *([^ ]+ +){8}/, "", process)
                sub(/ +$/, "", process)
                id = strtonum($3)
                key = process " " id " " $4
                if (!(key in count)) {
                  order[++n] = key
                  first[key] = $2 / 1e9
                  name[key] = process
                  pid[key] = $8
                  object[key] = $4
                  from[key] = (id in dataset) ? dataset[id] : "objset " id
                }
                count[key]++
                next
              }

              # txg birth state ndirty nread nwritten reads writes otime qtime wtime stime
              $3 == "C" && $6 > 0 {
                start = ($2 + $9 + $10 + $11) / 1e9
                if (start + $12 / 1e9 >= since)
                  printf "  %s wrote %d KiB\n", at(start), $6 / 1024
              }

              END {
                for (i = 1; i <= n && i <= 30; i++) {
                  key = order[i]
                  # Which service or container it is, if it still runs
                  unit = ""
                  file = "/proc/" pid[key] "/cgroup"
                  while ((getline line < file) > 0)
                    if (sub(/^0::/, "", line)) unit = line
                  close(file)
                  printf "  %s %s (pid %s %s) read %s object %s, %d times\n", \
                    at(first[key]), name[key], pid[key], unit, from[key], object[key], count[key]
                }
                if (n > 30) printf "  and %d more objects\n", n - 30
              }
            ' <(zfs list -H -o objsetid,name -t filesystem,volume -r pool) \
              <(echo "$reads") <(echo "$txgs")
          }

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
              # The request came up to a second before it was noticed
              since=$(($(cut -d. -f1 /proc/uptime) - 3))
              for drive in "''${drives[@]}"; do
                # Random place and direct, so that no cache can answer
                dd if="$drive" of=/dev/null bs=4096 count=1 skip="$SRANDOM" iflag=direct status=none &
              done
              wait
              if [ $((SECONDS - start)) -gt 2 ]; then
                echo "drives were asleep, all awake after $((SECONDS - start)) s. Around then:"
                # Reads and writes are only listed once they are done
                sleep 5
                log_cause "$since" || echo "could not read ZFS's history" >&2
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
