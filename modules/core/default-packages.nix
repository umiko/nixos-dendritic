{ config, ... }: {
  flake.nixosModules.default-packages = {
    imports = with config.flake.nixosModules; [
      vim
    ];
  };

  flake.homeModules.default-packages = {
    imports = with config.flake.homeModules; [
      btop
      git
    ];
  };
}
