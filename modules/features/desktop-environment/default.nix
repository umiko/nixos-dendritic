{ config, ... }: {
  flake.nixosModules.desktop-environment = {
    key = "desktop-environment";
    imports = with config.flake.nixosModules; [
      sddm
      kde
    ];
  };
}
