{
  flake.nixosModules.mullvad = {
    services.mullvad-vpn = {
      enable = true;
      # enable gui
      gui.enable = true;
    };
  };
}
