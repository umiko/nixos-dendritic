# llama.cpp with its Vulkan backend.
#
# As of 1.2.0 that backend builds its own copy of shaderc and downloads the
# sources during the build, which fails in the Nix sandbox, and nixpkgs doesn't
# supply them yet (seen 2026-12-30). So they are fetched here and passed in.
# Revisions and hashes are the ones in llama.cpp's
# ggml/src/ggml-vulkan/cmake/shaderc/sources.json; after an update that
# changes them, copy them over. Once pkgs.llama-cpp builds with vulkanSupport
# on its own, this file can go.
{
  lib,
  fetchurl,
  runCommand,
  llama-cpp,
}:
let
  sources = {
    shaderc = fetchurl {
      name = "shaderc.tar.gz";
      url = "https://codeload.github.com/google/shaderc/tar.gz/b64fd42c4a2a9d501c47aca5d3571f7673a5e9cc";
      sha256 = "b0f73c2f50df5f24e78fae6d04f1e95131c65ea3ea13fd8998a317a5d632a51f";
    };
    glslang = fetchurl {
      name = "glslang.tar.gz";
      url = "https://codeload.github.com/KhronosGroup/glslang/tar.gz/e1b562a8bed273a02f30b59b66a5d499793cede5";
      sha256 = "907174a24713c6202c146f164bf81783f1fbc79c8cb821a30f18f159eb980312";
    };
    spirv-tools = fetchurl {
      name = "spirv-tools.tar.gz";
      url = "https://codeload.github.com/KhronosGroup/SPIRV-Tools/tar.gz/ef96ed763b43b59b33b31b362f09a02b729fa1c9";
      sha256 = "82c62146083fd558735a3171cf97cfc47903ca7d368482e87f94bd44883c0f00";
    };
    spirv-headers = fetchurl {
      name = "spirv-headers.tar.gz";
      url = "https://codeload.github.com/KhronosGroup/SPIRV-Headers/tar.gz/04fd3caa1e8267e4d95c806cad901181728e1006";
      sha256 = "392f4801409aad9c4f1b77745f179952fd6264e4c8bd0fc1bc45dfa6807bf6d0";
    };
  };
  # Laid out like a shaderc checkout with its dependencies
  shadercSources = runCommand "llama-cpp-shaderc-sources" { } ''
    mkdir -p $out/third_party/{glslang,spirv-tools,spirv-headers}
    tar xzf ${sources.shaderc} --strip-components=1 -C $out
    for dep in glslang:${sources.glslang} spirv-tools:${sources.spirv-tools} spirv-headers:${sources.spirv-headers}; do
      tar xzf "''${dep#*:}" --strip-components=1 -C "$out/third_party/''${dep%%:*}"
    done
  '';
in
(llama-cpp.override { vulkanSupport = true; }).overrideAttrs (old: {
  cmakeFlags = old.cmakeFlags ++ [
    (lib.cmakeFeature "GGML_VULKAN_SHADERC_SOURCE_DIR" "${shadercSources}")
  ];
})
