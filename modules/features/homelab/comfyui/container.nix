# ComfyUI in its own container. Import this or comfyui, not both.
#
# The container shares the host's network; its state and the GPU's render node
# are bound in at the same paths, and nothing of the media pool is. Its own
# /var/lib holds nothing of value and stays on the system disk.
top@{ ... }:
{
  flake.nixosModules.comfyui-container =
    { config, lib, ... }:
    {
      key = "comfyui-container";

      containers.comfyui = {
        autoStart = true;
        privateNetwork = false;

        bindMounts = {
          "/mnt/stacks/comfyui" = {
            hostPath = "/mnt/stacks/comfyui";
            isReadOnly = false;
          };
          "/mnt/stacks/models/comfyui" = {
            hostPath = "/mnt/stacks/models/comfyui";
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
          imports = [ top.config.flake.nixosModules.comfyui ];
          # PyTorch and the Intel runtime are unfree
          nixpkgs.config.allowUnfree = true;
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

      networking.firewall.allowedTCPPorts = [ 8188 ];

      systemd.services."container@comfyui" = {
        after = [ "zfs-mount.service" ];
        wants = [ "zfs-mount.service" ];
      };

      # The model folders belong to you, so models can be put there without sudo
      systemd.tmpfiles.settings.comfyui-container = {
        "/mnt/stacks/comfyui".d = { };
        "/mnt/stacks/models".d.user = "umiko";
        "/mnt/stacks/models/comfyui".d.user = "umiko";
      }
      // lib.genAttrs' config.containers.comfyui.config.services.comfyui.modelFolders (
        folder: lib.nameValuePair "/mnt/stacks/models/comfyui/${folder}" { d.user = "umiko"; }
      );
    };
}
