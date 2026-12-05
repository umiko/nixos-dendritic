{ config, ... }:
{
  flake.nixosModules.osu =
    { pkgs, ... }:
    {
      imports = [
        config.flake.nixosModules.ctl490
      ];

      environment.systemPackages = with pkgs; [
        osu-lazer-bin
      ];
    };
}
