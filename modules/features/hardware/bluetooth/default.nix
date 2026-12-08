{
  flake.nixosModules.bluetooth = {
    key = "bluetooth";
    hardware.bluetooth.enable = true;
  };
}
