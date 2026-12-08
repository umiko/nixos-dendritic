{
  flake.homeModules.ffmpeg =
    { pkgs, ... }:
    {
      key = "ffmpeg";
      home.packages = [ pkgs.ffmpeg-full ];
    };
}
