{ inputs, config, ... }: {
  flake.nixosConfigurations.symboli-rudolf = inputs.nixpkgs.lib.nixosSystem {
    modules = with config.flake.nixosModules; [
      core
      host-module-symboli-rudolf
      user-umiko
      home-manager
      headless
    ];
  };
  flake.nixosModules.host-module-symboli-rudolf = {
    imports = [ ./_hardware-configuration.nix ];

    networking.hostName = "symboli-rudolf";
    # The NixOS release this machine was first installed on. Never bump it
    # on upgrades, see https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion
    system.stateVersion = "26.11";

    home-manager.users.umiko.imports = [ config.flake.homeModules.headless ];

    fastfetch.hostImage = ./resources/symboli-rudolf.png;
  };
}
