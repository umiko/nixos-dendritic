{ config, ... }: {
  flake.nixosModules.headful = {
    imports = with config.flake.nixosModules; [
      desktop-environment
      audio
      printer
      bluetooth
      default-packages
    ];
  };
  flake.homeModules.headful = {
    imports = with config.flake.homeModules; [
      dolphin
      helium
      vesktop
      mpv
      jellium
      claude-code
      spotify
      libreoffice
      obsidian
      ffmpeg
      default-packages
    ];
  };
}
