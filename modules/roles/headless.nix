{ config, ... }:
{
  flake.nixosModules.headless = {
    imports = with config.flake.nixosModules; [
      fastfetch
      openssh
      tailscale
      powertop
      default-packages
    ];
  };

  flake.homeModules.headless = {
    imports = with config.flake.homeModules; [
      ssh
      bash
      fastfetch
      default-packages
    ];
  };
}
