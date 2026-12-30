# symboli-rudolf's data pool: `stacks`, a ZFS mirror of the two Samsung 990 EVO
# Plus. The system itself is on a separate disk (ext4).
#
#   stacks/sillytavern  /var/lib/SillyTavern, with snapshots
#   stacks/models       /mnt/stacks/models, models for llama-cpp; no snapshots,
#                       they can be downloaded again
#
# A mirror and snapshots don't replace a backup on another machine.
#
# Disks, pool and datasets are described in _disko.nix.
{
  flake.nixosModules.host-module-symboli-rudolf =
    {
      boot.supportedFilesystems.zfs = true;
      # ZFS refuses to import a pool last used by a host with a different
      # hostid without -f. Random, and must never change.
      networking.hostId = "c2ff8b4e";

      # The models are put there by hand
      systemd.tmpfiles.settings.llama-cpp."/mnt/stacks/models".d.user = "umiko";
      nfsExports = [ "/mnt/stacks/models" ];

      # Leave the RAM to the language models: the read cache may otherwise take
      # nearly all of it
      boot.extraModprobeConfig = "options zfs zfs_arc_max=${toString (8 * 1024 * 1024 * 1024)}";

      services.zfs.autoScrub.enable = true;
      services.zfs.trim.enable = true;
      services.smartd.enable = true;

      services.sanoid = {
        enable = true;
        datasets."stacks/sillytavern" = {
          autosnap = true;
          autoprune = true;
          hourly = 24;
          daily = 30;
          monthly = 6;
          yearly = 0;
        };
      };
    };
}
