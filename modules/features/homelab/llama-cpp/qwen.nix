# Qwen3.6 35B for llama-cpp, a mixture of experts: only about 3B parameters are
# active per token, which is what makes it usable from normal RAM. Uncensored
# variant: it was altered to not refuse requests.
{
  flake.nixosModules.llama-cpp-qwen =
    { pkgs, ... }:
    let
      fetchModel =
        name: hash:
        pkgs.fetchurl {
          inherit name hash;
          url = "https://huggingface.co/HauhauCS/Qwen3.6-35B-A3B-Uncensored-HauhauCS-Aggressive/resolve/f12a584fecbeb5f20001130d8ecd66c9327ae685/${name}";
        };
    in
    {
      key = "llama-cpp-qwen";

      services.llama-cpp.models."qwen3.6-35b-a3b-uncensored" = {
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
    };
}
