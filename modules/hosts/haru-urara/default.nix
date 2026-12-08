{ inputs, config, ... }: {
  flake.nixosConfigurations.haru-urara = inputs.nixpkgs.lib.nixosSystem {
    modules = with config.flake.nixosModules; [
      core
      host-module-haru-urara
      user-umiko
      home-manager
      headless
    ];
  };
  flake.nixosModules.host-module-haru-urara = {
    imports = [ ./_hardware-configuration.nix ];

    networking.hostName = "haru-urara";
    # The NixOS release this machine was first installed on. Never bump it
    # on upgrades, see https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion
    system.stateVersion = "26.11";

    home-manager.users.umiko.imports = [ config.flake.homeModules.headless ];

    fastfetch.hostImage = ./resources/haru-urara.png;
  };
}
