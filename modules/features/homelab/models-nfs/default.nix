# The model folders of the AI services, mounted on demand over the LAN, so
# models can be put there from a desktop: llama-cpp's on symboli-rudolf at
# /mnt/models/llama, ComfyUI's on oguri-cap at /mnt/models/comfyui.
{
  flake.nixosModules.models-nfs =
    let
      options = [
        # Mounted when first opened, never at boot (why: see media-nfs)
        "x-systemd.automount"
        "x-systemd.idle-timeout=600"
        "noauto"
        "nofail"
        "_netdev"
        "nfsvers=4"
        "x-systemd.mount-timeout=10s"
      ];
    in
    {
      key = "models-nfs";
      boot.supportedFilesystems = [ "nfs" ];

      fileSystems = {
        "/mnt/models/llama" = {
          device = "symboli-rudolf.arpa:/mnt/stacks/models";
          fsType = "nfs";
          inherit options;
        };
        "/mnt/models/comfyui" = {
          device = "oguri-cap.arpa:/mnt/stacks/models/comfyui";
          fsType = "nfs";
          inherit options;
        };
      };
    };
}
