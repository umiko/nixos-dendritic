{
  flake.nixosModules.t300rs = { config, pkgs, ... }: {
    boot.extraModulePackages = [
      # Thrustmaster Racing-Wheel drivers with ffb
      config.boot.kernelPackages.hid-tmff2
    ];

    boot.blacklistedKernelModules = [
      # blacklists the original thrustmaster driver
      "hid_thrustmaster"
    ];

    boot.kernelModules = [ "hid-tmff-new" ];

    # set ffb to be finer
    boot.extraModprobeConfig = ''
      options hid-tmff-new timer_msecs=4
    '';

    environment.systemPackages = with pkgs; [
      oversteer
    ];
  };
}
