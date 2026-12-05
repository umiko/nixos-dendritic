{
  flake.nixosModules.mullvad = {
    key = "mullvad";
    services.mullvad-vpn = {
      enable = true;
      # enable gui
      gui.enable = true;
    };
  };
}
