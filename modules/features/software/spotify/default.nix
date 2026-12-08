{
  flake.homeModules.spotify =
    { pkgs, ... }:
    {
      key = "spotify";
      home.packages = [ pkgs.spotify ];
    };
}
