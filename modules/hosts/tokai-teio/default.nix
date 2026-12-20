{ inputs, config, ... }: {
  flake.nixosConfigurations.tokai-teio = inputs.nixpkgs.lib.nixosSystem {
    modules = with config.flake.nixosModules; [
      core
      host-module-tokai-teio
      user-umiko
      home-manager
      headful
      development
      steam
      mullvad
      koyomi-nfs
      tailscale
    ];
  };
  flake.nixosModules.host-module-tokai-teio = {
    imports = [ ./_hardware-configuration.nix ];

    # Intel thermal management. power-profiles-daemon (via Plasma) handles the
    # policy side, but nothing was managing passive cooling trip points, which is
    # what keeps this laptop off its thermal throttle under sustained load.
    services.thermald.enable = true;

    networking.hostName = "tokai-teio";
    # The NixOS release this machine was first installed on. Never bump it
    # on upgrades, see https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion
    system.stateVersion = "26.05";

    home-manager.users.umiko.imports = with config.flake.homeModules; [
      headful
      development
    ];

    fastfetch.hostImage = ./resources/tokai-teio.png;
  };
}
