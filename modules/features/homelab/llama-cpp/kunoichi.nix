# Kunoichi-DPO-v2 7B for llama-cpp, a small roleplay model based on Mistral.
{
  flake.nixosModules.llama-cpp-kunoichi =
    { pkgs, ... }:
    {
      key = "llama-cpp-kunoichi";

      services.llama-cpp.models.kunoichi-dpo-v2-7b = {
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
    };
}
