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
      media-nfs-remote
      tailscale
    ];
  };
  flake.nixosModules.host-module-tokai-teio =
    { pkgs, ... }:
    let
      # Latest mainline rather than the fleet-wide stable series. The NVIDIA
      # module below is built from the same package set, so the two always
      # match.
      #
      # Pinned to 7.3: legacy_580 (580.196.07) doesn't build against 7.4
      # (drm_crtc_funcs lost .reset, 2026-12-26). Back to linuxPackages_latest
      # once nixpkgs' legacy_580 builds there (see Workarounds in Obsidian).
      kernelPackages = pkgs.linuxPackages_7_3;
    in
    {
      imports = [ ./_hardware-configuration.nix ];

      boot.kernelPackages = kernelPackages;

      # GTX 1050 (Pascal) next to the Intel HD 630, which drives the panel.
      # nouveau can't reclock Pascal, so the card sat at its boot clocks: apps
      # that picked it (Jellium) rendered slower than on the iGPU. The
      # proprietary driver runs it at full speed.
      #
      # The 580 series is NVIDIA's last for Pascal (stable is past it), and
      # Pascal needs the closed kernel module: the open one is Turing+ only.
      #
      # Despite the name this starts no X server (services.xserver.enable stays
      # off; Plasma and SDDM run on Wayland): hardware.nvidia only takes effect
      # when "nvidia" is in this list.
      services.xserver.videoDrivers = [
        "modesetting"
        "nvidia"
      ];
      hardware.nvidia = {
        package = kernelPackages.nvidiaPackages.legacy_580;
        open = false;
        modesetting.enable = true;
        # Saves VRAM across suspend; without it resume can come back with a
        # broken desktop. (finegrained runtime power-off needs Turing+.)
        powerManagement.enable = true;
        # The iGPU keeps rendering the desktop; the dGPU only wakes for
        # programs started through `nvidia-offload <cmd>`.
        prime = {
          offload = {
            enable = true;
            enableOffloadCmd = true;
          };
          intelBusId = "PCI:0:2:0"; # 0000:00:02.0
          nvidiaBusId = "PCI:1:0:0"; # 0000:01:00.0
        };
      };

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
    };
}
