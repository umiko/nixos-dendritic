{
  flake.nixosModules.steam = { pkgs, ... }: {

    # for proper deduplication, give the module a key.
    key = "steam";

    # potential vr performance improvement
    programs.gamemode.enable = true;

    programs.steam = {
      enable = true;
      remotePlay.openFirewall = true; # Open ports in the firewall for Steam Remote Play
      dedicatedServer.openFirewall = true; # Open ports in the firewall for Source Dedicated Server
      localNetworkGameTransfers.openFirewall = true; # Open ports in the firewall for Steam Local Network Game Transfers
      protontricks.enable = true;
      extraCompatPackages = [ pkgs.proton-ge-bin ];
      # Steam's bubblewrap sandbox bind-mounts every top-level host directory,
      # submounts included, and by default aborts the launch if one of them
      # can't be remounted, e.g. an automounted network share whose server is
      # unreachable. --not-a-security-boundary turns that into a warning. The
      # sandbox already shares /home, /run and the rest of the host, so it never
      # was a security boundary.
      package = pkgs.steam.override {
        extraBwrapArgs = [ "--not-a-security-boundary" ];
      };
    };
  };
}
