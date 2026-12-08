{
  flake.homeModules.mpv = { pkgs, ... }: {
    key = "mpv";
    programs.mpv = {
      enable = true;
      package = (
        pkgs.mpv.override {
          mpv-unwrapped = pkgs.mpv-unwrapped.override {
            ffmpeg = pkgs.ffmpeg-full;
            waylandSupport = true;
          };
        }
      );
    };
  };
}
