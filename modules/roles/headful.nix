{ config, ... }: {
  flake.homeModules.headful = {
    imports = with config.flake.homeModules; [
      dolphin
      helium
      vesktop
    ];
  };

  flake.nixosModules.headful = {
    imports = with config.flake.nixosModules; [
      desktop-environment
      audio
      printer
    ];
  };
}
