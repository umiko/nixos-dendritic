# Immich in its own container, with its own Postgres. Import this or immich,
# not both.
#
# The container shares the host's network; the media and the GPU's render
# node are bound in at the same paths, and its /var/lib (Immich's state and
# its Postgres) lives on the stacks mirror.
top@{ ... }:
{
  flake.nixosModules.immich-container =
    { config, ... }:
    {
      key = "immich-container";

      containers.immich = {
        autoStart = true;
        privateNetwork = false;

        bindMounts = {
          "/var/lib" = {
            hostPath = "/mnt/stacks/immich/var-lib";
            isReadOnly = false;
          };
          "/pool/media/immich" = {
            hostPath = "/pool/media/immich";
            isReadOnly = false;
          };
          "/dev/dri/renderD128" = {
            hostPath = "/dev/dri/renderD128";
            isReadOnly = false;
          };
        };
        allowedDevices = [
          {
            node = "/dev/dri/renderD128";
            modifier = "rw";
          }
        ];

        config = {
          imports = [ top.config.flake.nixosModules.immich ];
          # It would rewrite the host's firewall rules
          networking.firewall.enable = false;
          # The host's resolv.conf is only copied in when the container starts,
          # which at boot can be before the host has DNS
          # (networking.nameservers has no effect without CAP_NET_ADMIN)
          networking.resolvconf.enable = false;
          environment.etc."resolv.conf".text = "nameserver ${top.config.private.networking.homelab.dns}\n";
          system.stateVersion = config.system.stateVersion;
        };
      };

      networking.firewall.allowedTCPPorts = [ 2283 ];

      systemd.services."container@immich" = {
        after = [ "zfs-mount.service" ];
        wants = [ "zfs-mount.service" ];
      };

      systemd.tmpfiles.settings.immich-container."/mnt/stacks/immich/var-lib".d = { };
    };
}
