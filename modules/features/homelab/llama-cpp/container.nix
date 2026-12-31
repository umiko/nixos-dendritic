# llama-cpp in its own container. Import this or llama-cpp, not both. The host
# picks the models: `containers.llama-cpp.config.imports`.
#
# The container shares the host's network; the folder for models added by hand
# and the GPU's render node are bound in at the same paths. Its own /var/lib
# holds nothing of value and stays on the system disk.
top@{ ... }:
{
  flake.nixosModules.llama-cpp-container =
    { config, lib, ... }:
    let
      # Next to ComfyUI's, which has /mnt/stacks/models/comfyui
      modelsDir = "/mnt/stacks/models/llama";
    in
    {
      key = "llama-cpp-container";

      containers.llama-cpp = {
        autoStart = true;
        privateNetwork = false;

        bindMounts = {
          ${modelsDir} = {
            hostPath = modelsDir;
            isReadOnly = true;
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
          imports = [ top.config.flake.nixosModules.llama-cpp ];
          services.llama-cpp.modelFolder = modelsDir;
          # Created on the host; in here it is read-only
          systemd.tmpfiles.settings.llama-cpp = lib.mkForce { };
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

      networking.firewall.allowedTCPPorts = [
        config.containers.llama-cpp.config.services.llama-cpp.settings.port
      ];

      systemd.services."container@llama-cpp" = {
        after = [ "zfs-mount.service" ];
        wants = [ "zfs-mount.service" ];
      };

      # Belongs to you, so models can be put there without sudo
      systemd.tmpfiles.settings.llama-cpp-container = {
        "/mnt/stacks/models".d.user = "umiko";
        ${modelsDir}.d.user = "umiko";
      };
    };
}
