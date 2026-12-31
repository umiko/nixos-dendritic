{ inputs, config, ... }:
{
  flake.nixosConfigurations.oguri-cap = inputs.nixpkgs.lib.nixosSystem {
    modules = with config.flake.nixosModules; [
      core
      host-module-oguri-cap
      user-umiko
      home-manager
      headless
      sops
      disko
      rtl8125
      intel-arc-fan
      group-nfs-access
      nfs-server
      jellyfin-container
      immich-container
      comfyui-container
      llama-cpp-container
      vpn-confinement
      private-services-oguri-cap
    ];
  };

  flake.nixosModules.host-module-oguri-cap = {
    imports = [
      ./_hardware-configuration.nix
      ./_disko.nix
    ];

    networking.hostName = "oguri-cap";
    # The NixOS release this machine was first installed on. Never bump it
    # on upgrades, see https://nixos.org/manual/nixos/stable/options#opt-system.stateVersion
    system.stateVersion = "27.05";

    home-manager.users.umiko.imports = [ config.flake.homeModules.headless ];

    sops.defaultSopsFile = ../../../secrets/oguri-cap.yaml;
    # Mullvad WireGuard config for the vpn-confinement namespace, named after
    # the device name Mullvad gave its key
    sops.secrets.vpn-wireguard.key = "mullvad-config-merry-bat";

    # Small enough to stay in VRAM next to ComfyUI's models
    containers.llama-cpp.config = {
      imports = [ config.flake.nixosModules.llama-cpp-kunoichi ];
      services.llama-cpp.models.kunoichi-dpo-v2-7b.load-on-startup = true;
    };

    # APST off for every NVMe drive. A WD SN850X dropped off the bus and took
    # the kernel down with it on 2026-11-01 (then still under Proxmox); with
    # APST off it has not happened since. Costs a little idle power, which
    # the HDDs dwarf anyway.
    boot.kernelParams = [ "nvme_core.default_ps_max_latency_us=0" ];
  };
}
