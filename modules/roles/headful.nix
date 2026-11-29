{ config, ... }: {
  flake.homeModules.headful = {
    imports = with config.flake.homeModules; [
      dolphin
      helium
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
