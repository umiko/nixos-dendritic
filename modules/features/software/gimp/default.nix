{
  flake.homeModules.gimp =
    { pkgs, ... }:
    {
      key = "gimp";
      home.packages = [ pkgs.gimp ];
    };
}
