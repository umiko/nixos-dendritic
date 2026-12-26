# PostgreSQL for the service it's imported with. On the host one shared
# instance in /mnt/stacks/postgresql/<major>; in a container the service's
# own, in the container's /var/lib, socket only (the network is the host's).
{
  flake.nixosModules.postgresql =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      stateRoot = "/mnt/stacks/postgresql";
      onHost = !config.boot.isContainer;
    in
    {
      key = "postgresql";

      services.postgresql = {
        enable = true;
        # Pinned: a new major version can't read the old data directory
        package = pkgs.postgresql_18;
        dataDir = lib.mkIf onHost "${stateRoot}/${config.services.postgresql.package.psqlSchema}";
        settings.listen_addresses = lib.mkIf (!onHost) (lib.mkForce "");
      };

      # The data is on ZFS, mounted by zfs-mount.service
      systemd.services.postgresql = lib.mkIf onHost {
        after = [ "zfs-mount.service" ];
        wants = [ "zfs-mount.service" ];
      };

      # The module only creates the default data directory
      systemd.tmpfiles.settings."10-postgresql" = lib.mkIf onHost {
        ${stateRoot}.d = {
          user = "postgres";
          group = "postgres";
          mode = "0750";
        };
        ${config.services.postgresql.dataDir}.d = {
          user = "postgres";
          group = "postgres";
          mode = "0700";
        };
      };
    };
}
