# llama.cpp's server running chat models: web chat on http://<host>:8080,
# OpenAI-compatible API at http://<host>:8080/v1 (LAN and Tailscale).
#
# It has no login and no API key: whoever reaches the port can use it. Chats
# made in the web UI are kept by the browser, not by the server.
#
# Runs on the integrated GPU through Vulkan. One model is in RAM at a time;
# picking another one in the web UI, or naming it in an API request, swaps them.
# There is one to start with, declared below and kept in the Nix store. More can
# be put into /mnt/stacks/models: a .gguf file, or a folder with the .gguf and
# its mmproj-*.gguf (image input). New ones show up after a restart.
{ config, ... }:
let
  flakeModules = config.flake.nixosModules;
in
{
  flake.nixosModules.llama-cpp =
    { lib, pkgs, ... }:
    let
      renderNode = "/dev/dri/renderD128";
      modelsDir = "/mnt/stacks/models";
      # Qwen3.6 35B, a mixture of experts: only about 3B parameters are active
      # per token, which is what makes it usable from normal RAM. Uncensored
      # variant: it was altered to not refuse requests.
      fetchModel =
        name: hash:
        pkgs.fetchurl {
          inherit name hash;
          url = "https://huggingface.co/HauhauCS/Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive/resolve/f12a584fecbeb5f20001130d8ecd66c9327ae685/${name}";
        };
    in
    {
      key = "llama-cpp";
      imports = [ flakeModules.sandbox ];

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
            (pkgs.formats.ini { }).generate "llama-cpp-models.ini" {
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
              "qwen3.6-35b-a3b-uncensored" = {
                load-on-startup = true;
                model = fetchModel "Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive-Q4_K_P.gguf" "sha256-jTRKQzbY6n2gy/wSeS0UceVovnq+iTDFImBpi/0B1zE=";
                # Lets it look at images
                mmproj = fetchModel "mmproj-Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive-f16.gguf" "sha256-yOcCNEqB+MImqRSqmA7W4fYEvOk3Tx/tjmXIlpCK9BQ=";
                # The model card asks for at least 128K
                ctx-size = 131072;

                # Guesses the next token, which the model then checks: replies
                # come 5 to 10% faster in roleplay. Guessing 2 was slower than
                # 1, and 3 slower than none (measured on symboli-rudolf). Made
                # for the original Qwen3.6, but works with this variant.
                spec-type = "draft-mtp";
                spec-draft-n-max = 1;
                spec-draft-ngl = 99;
                spec-draft-model = pkgs.fetchurl {
                  name = "Qwen3.6-35B-A3B-mtp-Q4_K_M.gguf";
                  url = "https://huggingface.co/tomngdev/MTP-Qwen3.6-35B-A3B-GGUF/resolve/180800540ccfee763ff15f4150dfa446237d203b/mtp-Q4_K_M.gguf";
                  hash = "sha256-KSSEvo/wEWdZxpL0mE+Mm5h+1SL/L6IrMuvfKKLk93A=";
                };

                # The model authors' settings for thinking mode; clients can
                # send their own
                temp = 1.0;
                top-p = 0.95;
                top-k = 20;
                min-p = 0;
                presence-penalty = 1.5;
              };
              # A small roleplay model (Mistral 7B)
              "kunoichi-dpo-v2-7b" = {
                model = pkgs.fetchurl {
                  url = "https://huggingface.co/brittlewis12/Kunoichi-DPO-v2-7B-GGUF/resolve/379db0ed3dab28014e08c29021094f07ba41a8e6/kunoichi-dpo-v2-7b.Q5_K_M.gguf";
                  hash = "sha256-gqWR7oPlp38+407xGYVrK8ul90j9c+FPYKYHINvetW8=";
                };
                # The most it was made for
                ctx-size = 8192;
                # Alpaca. The file has no prompt format of its own, and
                # llama.cpp would use ChatML. SillyTavern applies its own.
                chat-template-file = pkgs.writeText "alpaca.jinja" ''
                  {%- if messages[0].role != "system" -%}
                  {{- "Below is an instruction that describes a task. Write a response that appropriately completes the request.\n\n" -}}
                  {%- endif -%}
                  {%- for message in messages -%}
                  {%- if message.role == "system" -%}
                  {{- message.content + "\n\n" -}}
                  {%- elif message.role == "assistant" -%}
                  {{- "### Response:\n" + message.content + eos_token + "\n\n" -}}
                  {%- else -%}
                  {{- "### Instruction:\n" + message.content + "\n\n" -}}
                  {%- endif -%}
                  {%- endfor -%}
                  {%- if add_generation_prompt -%}
                  {{- "### Response:\n" -}}
                  {%- endif -%}
                '';
              };
            }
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
}
