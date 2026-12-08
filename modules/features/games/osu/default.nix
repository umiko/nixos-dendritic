{ config, ... }:
{
  flake.nixosModules.osu =
    { pkgs, ... }:
    {
      key = "osu";
      imports = [
        config.flake.nixosModules.ctl490
      ];

      environment.systemPackages = with pkgs; [
        osu-lazer-bin
      ];
    };
}
