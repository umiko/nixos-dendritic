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
      llama-cpp-qwen
      llama-cpp-kunoichi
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

    services.llama-cpp.models."qwen3.6-35b-a3b-uncensored".load-on-startup = true;

    # SillyTavern: llama-cpp for text and ComfyUI for images, both on oguri-cap
    services.sillytavern = {
      # The prompt format of Kunoichi
      template = "Alpaca";
      userSettings = {
        main_api = "textgenerationwebui";
        # All that Kunoichi can take
        max_context = 8192;
        # Short replies, to leave room for one's own; about a paragraph
        amount_gen = 170;
        textgenerationwebui_settings = {
          type = "llamacpp";
          server_urls.llamacpp = "http://${top.config.private.networking.hosts.oguri-cap}:8080";
          llamacpp_model = "kunoichi-dpo-v2-7b";
          # Less random than the defaults (1.0, 0.01, 0.95), so that characters
          # contradict themselves less. Top P is off, Min P does the filtering.
          temp = 0.7;
          min_p = 0.05;
          top_p = 1;
        };
        power_user.auto_connect = true;
        # Drops the sentence that the limit above cuts off
        power_user.trim_sentences = true;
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
