top@{ inputs, config, ... }: {
  flake.nixosConfigurations.symboli-rudolf = inputs.nixpkgs.lib.nixosSystem {
    modules = with config.flake.nixosModules; [
      core
      host-module-symboli-rudolf
      user-umiko
      home-manager
      headless
      disko
      nfs-server
      tailnet-share
      llama-cpp
      sillytavern
      private-services-symboli-rudolf
    ];
  };
  flake.nixosModules.host-module-symboli-rudolf = { config, ... }: {
    imports = [
      ./_hardware-configuration.nix
      ./_disko.nix
    ];

    networking.hostName = "symboli-rudolf";

    # https://kinoplex.<tailnet>.ts.net, shared with friends: Jellyfin on oguri-cap
    tailnetShares.kinoplex = {
      target = "http://${top.config.private.networking.hosts.oguri-cap}:8096";
      address = "192.168.16.2";
    };
    networking.nat.externalInterface = "eno5np1";

    # SillyTavern: llama-cpp for text, ComfyUI on oguri-cap for images
    services.sillytavern = {
      # The prompt format of Qwen models
      template = "ChatML";
      userSettings = {
        main_api = "textgenerationwebui";
        textgenerationwebui_settings = {
          type = "llamacpp";
          server_urls.llamacpp = "http://127.0.0.1:${toString config.services.llama-cpp.settings.port}";
          llamacpp_model = "qwen3.6-35b-a3b-uncensored";
        };
        power_user.auto_connect = true;
        extension_settings.sd = {
          source = "comfy";
          comfy_type = "standard";
          comfy_url = "http://${top.config.private.networking.hosts.oguri-cap}:8188";
        };
      };
    };

    # The NixOS release this machine was first installed on. Never bump it
    # on upgrades, see https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion
    system.stateVersion = "26.11";

    home-manager.users.umiko.imports = [ top.config.flake.homeModules.headless ];
  };
}
