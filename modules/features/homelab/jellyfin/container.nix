# Jellyfin in its own container. Import this or jellyfin, not both.
#
# The container shares the host's network; its state, the library and the GPU's
# render node are bound in at the same paths, so the service inside sets up
# its /config, /cache and /data exactly as on the host. Its own /var/lib holds
# nothing of value and stays on the system disk.
top@{ ... }:
{
  flake.nixosModules.jellyfin-container =
    { config, ... }:
    {
      key = "jellyfin-container";

      containers.jellyfin = {
        autoStart = true;
        privateNetwork = false;

        bindMounts = {
          "/mnt/stacks/jellyfin" = {
            hostPath = "/mnt/stacks/jellyfin";
            isReadOnly = false;
          };
          "/pool/media/library" = {
            hostPath = "/pool/media/library";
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
          imports = [ top.config.flake.nixosModules.jellyfin ];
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

      networking.firewall = {
        allowedTCPPorts = [ 8096 ];
        allowedUDPPorts = [ 7359 ];
      };

      systemd.services."container@jellyfin" = {
        after = [ "zfs-mount.service" ];
        wants = [ "zfs-mount.service" ];
      };
    };
}
