# ComfyUI: image generation on http://<host>:8188 (LAN and Tailscale), on an
# Intel Arc. Runs on the host when imported; comfyui-container runs it in a
# container instead.
#
# It has no login: whoever reaches the port can use it, and read and delete
# what others made.
#
# Everything it keeps (images in output/, workflows in user/) is in
# /mnt/stacks/comfyui. The models listed below come from the Nix store and are
# linked in there. Models added by hand go to /mnt/stacks/models/comfyui, which
# it only reads.
#
# Custom nodes are Python code running with the service's rights, so there is
# no ComfyUI-Manager to install them from the browser; add packages with
# services.comfyui.extraPackages.
{ config, ... }:
let
  flakeModules = config.flake.nixosModules;
in
{
  flake.nixosModules.comfyui =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      dataDir = "/mnt/stacks/comfyui";
      renderNode = "/dev/dri/renderD128";
    in
    {
      key = "comfyui";
      imports = [ flakeModules.sandbox ];

      options.services.comfyui.modelFolders = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [
          "checkpoints"
          "loras"
          "vae"
          "embeddings"
          "upscale_models"
          "controlnet"
          "diffusion_models"
          "text_encoders"
          "clip_vision"
        ];
        description = ''
          Kinds of models ComfyUI looks for in /mnt/stacks/models/comfyui, each
          in a folder of that name.
        '';
      };

      config = {
        networking.firewall.allowedTCPPorts = [ 8188 ];

        services.comfyui = {
          enable = true;
          package = pkgs.comfyui.override {
            python3 = pkgs.python3.override {
              packageOverrides = pkgs.callPackage ./_torch-xpu.nix { };
            };
          };
          inherit dataDir;
          listen = [ "0.0.0.0" ];
          # Without the nodes that call paid online services, and the web UI may
          # not contact the internet
          extraArgs = [
            "--offline"
            "--extra-model-paths-config=${
              (pkgs.formats.yaml { }).generate "comfyui-model-paths.yaml" {
                by_hand = lib.genAttrs config.services.comfyui.modelFolders lib.id // {
                  base_path = "/mnt/stacks/models/comfyui";
                };
              }
            }"
          ];

          models = [
            {
              # Anime model based on SDXL, prompted with Danbooru-style tags.
              # Made for about 1 megapixel (e.g. 832x1216), 25-28 steps, CFG 5,
              # sampler euler_ancestral.
              name = "animagine-xl-4.0-opt.safetensors";
              url = "https://huggingface.co/cagliostrolab/animagine-xl-4.0/resolve/2b7c1b397761bf5bd3cc42e5b39ec99314a75a96/animagine-xl-4.0-opt.safetensors";
              hash = "sha256-YyfsqYv7ZTjdek7c4iSEobvFeoz/axHQddQNoa+4R6w=";
              installPaths = "checkpoints";
            }
          ];
        };

        # Pinned, so the state keeps its owner on a new machine
        users.users.comfyui.uid = 13012;
        users.groups.comfyui.gid = 13012;

        # The Arc's Level Zero driver, which PyTorch talks to, and its OpenCL
        # driver, which oneDNN needs besides: without it every image fails with
        # "could not create a primitive" (seen 2026-12-30)
        hardware.graphics = {
          enable = true;
          extraPackages = [ pkgs.intel-compute-runtime ];
        };

        systemd.services.comfyui = {
          # The state is on ZFS, mounted by zfs-mount.service (no unit in a
          # container, where the host orders the container instead)
          after = [ "zfs-mount.service" ];
          wants = [ "zfs-mount.service" ];

          environment = {
            LD_LIBRARY_PATH = "/run/opengl-driver/lib";
            OCL_ICD_VENDORS = "/run/opengl-driver/etc/OpenCL/vendors";
          };

          # No MemoryDenyWriteExecute: the GPU compiler and PyTorch's JIT need it
          sandbox = true;
          serviceConfig = {
            PrivateDevices = lib.mkForce true;
            BindPaths = [ renderNode ];
            DeviceAllow = lib.mkForce [ "${renderNode} rw" ];
            # Reads /proc/meminfo and cpuinfo to decide what fits in memory
            ProcSubset = lib.mkForce "all";
            ProtectHome = lib.mkForce true;
            UMask = "0077";
            NoExecPaths = [
              dataDir
              "-/mnt/stacks/models"
            ];
          };
        };
      };
    };
}
