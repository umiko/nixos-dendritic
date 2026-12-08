{ config, ... }: {
  flake.nixosModules.audio = {
    key = "audio";
    imports = with config.flake.nixosModules; [
      pipewire
    ];
  };
}
