{ inputs, config, ... }: {
  flake.nixosConfigurations.gold-ship = inputs.nixpkgs.lib.nixosSystem {
    modules = with config.flake.nixosModules; [
      core
      host-module-gold-ship
      user-umiko
      home-manager
      headful
      development
      steam
      mullvad
      mullvad-homelab-fix
      tailscale
      media-nfs
      models-nfs
      vr
      intel-i226
      mods-vrchat
      poe2
    ];
  };
  flake.nixosModules.host-module-gold-ship = { lib, pkgs, ... }: {
    imports = [ ./_hardware-configuration.nix ];

    # Only gold-ship's own key, none from umiko's other machines.
    users.users.umiko.openssh.authorizedKeys.keys = lib.mkForce [
      config.private.sshKeys.umiko.gold-ship
    ];

    # AMD GPU compute (ROCm/HIP). Host-scoped rather than shared: it pulls the
    # whole ROCm toolchain into anything that can use it (ffmpeg-full and so mpv),
    # which is dead weight on a host without an AMD GPU.
    nixpkgs.config.rocmSupport = true;

    # Track the latest mainline kernel rather than the fleet-wide stable series.
    boot.kernelPackages = pkgs.linuxPackages_latest;

    # btusb turns on USB autosuspend for the TP-Link (RTL8761BU) dongle itself,
    # regardless of usbcore.autosuspend=-1. With it on, BLE connections drop a
    # few seconds after connecting.
    boot.extraModprobeConfig = ''
      options btusb enable_autosuspend=0
    '';

    networking.hostName = "gold-ship";
    # The NixOS release this machine was first installed on. Never bump it
    # on upgrades, see https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion
    system.stateVersion = "26.05";

    home-manager.users.umiko = {
      imports = with config.flake.homeModules; [
        headful
        development
        gimp
        google-chrome
      ];

      # gold-ship has HDR monitors
      programs.mpv.config = {
        tone-mapping = "bt.2390";
        # target-peak = 400; # needed when the compositor does not provide it.
        hdr-compute-peak = "yes";
      };
    };
  };
}
