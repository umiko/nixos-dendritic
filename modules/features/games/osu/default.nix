{
  flake.nixosModules.osu =
    { pkgs, config, ... }:
    {
      imports = [
        config.flake.nixosModules.ctl490
      ];

      environment.systemPackages = with pkgs; [
        osu-lazer-bin
      ];
    };
}
