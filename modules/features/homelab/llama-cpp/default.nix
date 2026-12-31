# llama.cpp's server running chat models: web chat on http://<host>:8080,
# OpenAI-compatible API at http://<host>:8080/v1 (LAN and Tailscale). Runs on
# the host when imported; llama-cpp-container runs it in a container instead.
#
# It has no login and no API key: whoever reaches the port can use it. Chats
# made in the web UI are kept by the browser, not by the server.
#
# Runs on the GPU through Vulkan. One model is loaded at a time; picking another
# one in the web UI, or naming it in an API request, swaps them.
#
# Brings no model by itself: import the llama-cpp-<model> modules next to it,
# which declare theirs in `services.llama-cpp.models` and keep them in the Nix
# store. More can be put into the models folder: a .gguf file, or a folder with
# the .gguf and its mmproj-*.gguf (image input). New ones show up after a
# restart.
{ config, ... }:
let
  flakeModules = config.flake.nixosModules;
in
{
  flake.nixosModules.llama-cpp =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.llama-cpp;
      renderNode = "/dev/dri/renderD128";
      modelsDir = cfg.modelFolder;
    in
    {
      key = "llama-cpp";
      imports = [ flakeModules.sandbox ];

      options.services.llama-cpp.modelFolder = lib.mkOption {
        type = lib.types.str;
        default = "/mnt/stacks/models";
        description = "Where models added by hand are looked for.";
      };

      options.services.llama-cpp.models = lib.mkOption {
        type =
          with lib.types;
          attrsOf (
            attrsOf (oneOf [
              package
              bool
              int
              float
              str
            ])
          );
        default = { };
        description = ''
          Models by the name clients ask for, each with llama-server's options
          for it (without the leading dashes). `load-on-startup` loads it when
          the server starts instead of at the first request.
        '';
      };

      config = {
        services.llama-cpp = {
          enable = true;
          package = pkgs.callPackage ./_package.nix { };
          openFirewall = true;
          settings = {
            host = "0.0.0.0";
            port = 8080;
            jinja = true;
            models-dir = modelsDir;
            models-max = 1;
            models-preset = toString (
              (pkgs.formats.ini { }).generate "llama-cpp-models.ini" (
                {
                  # Every model, unless its own section says otherwise
                  "*" = {
                    gpu-layers = 99;
                    # One conversation at a time, so each gets the whole context
                    parallel = 1;
                    ctx-size = 32768;
                    # Reads long prompts about a third faster than the default of 512
                    # (448 instead of 337 tokens/s, measured on symboli-rudolf)
                    ubatch-size = 2048;
                  };
                }
                // cfg.models
              )
            );
          };
        };

        # Also there when nothing is mounted on it: the server doesn't start
        # without the folder
        systemd.tmpfiles.settings.llama-cpp.${modelsDir}.d = { };

        # Mesa's Vulkan driver
        hardware.graphics.enable = true;

        systemd.services.llama-cpp = {
          # Mesa's shader cache; compiling them again takes a while
          environment.XDG_CACHE_HOME = "/var/cache/llama-cpp";

          sandbox = true;
          serviceConfig = {
            PrivateDevices = lib.mkForce true;
            BindPaths = [ renderNode ];
            DeviceAllow = [ "${renderNode} rw" ];
            NoExecPaths = [
              "/var/lib/llama-cpp"
              "/var/cache/llama-cpp"
              modelsDir
            ];
          };
        };
      };
    };
}
