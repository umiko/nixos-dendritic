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
      group-nfs-access
      jellyfin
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

    # APST off for every NVMe drive. A WD SN850X dropped off the bus and took
    # the kernel down with it on 2026-11-01 (then still under Proxmox); with
    # APST off it has not happened since. Costs a little idle power, which
    # the HDDs dwarf anyway.
    boot.kernelParams = [ "nvme_core.default_ps_max_latency_us=0" ];
  };
}
