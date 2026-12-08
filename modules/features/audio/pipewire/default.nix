{
  flake.nixosModules.pipewire = {
    key = "pipewire";
    services.pipewire = {
      enable = true;
      pulse.enable = true;
    };
  };
}
