{
  flake.nixosModules.vr =
    {
      pkgs,
      inputs,
      config,
      ...
    }:

    {
      # The nixpkgs-xr overlay, which replaces the XR packages below (wivrn,
      # xrizer, wayvr, monado, ...) with much newer upstream revisions than
      # nixos-unstable carries. Imported here rather than from the host so that
      # importing this file is all a host has to do: without the overlay
      # everything still evaluates, it just silently falls back to the older
      # nixpkgs versions. It applies to services.wivrn below too, since that
      # module takes its package from pkgs.wivrn.
      # imports = [ inputs.nixpkgs-xr.nixosModules.nixpkgs-xr ];

      imports = [ config.flake.nixosModules.steam ];

      # required for lighthouse-steamvr
      hardware.bluetooth.enable = true;

      # Stream VR games to Wireless Headsets
      services.wivrn = {
        enable = true;
        openFirewall = true;
        autoStart = false;
        steam = {
          enable = true;
          importOXRRuntimes = true;
        };
      };

      programs.steam.extraCompatPackages = [
        # Make the VRChat Video Players work
        # pkgs.proton-ge-rtsp-bin
      ];

      environment.systemPackages = with pkgs; [
        # VR Compositor
        xrizer

        # Manages SteamVR Lighthouses
        lighthouse-steamvr

        # Calibrate Lighthouses (in my experience not needed)
        #envision

        # Merge Tracking Coordinate Systems
        motoc

        # Overlays and Space mover
        wayvr
      ];

      # USB access for Valve Index controllers / HTC tracker dongles
      hardware.steam-hardware.enable = true;

      # Real-time scheduling for smooth tracking
      security.rtkit.enable = true;
    };

}
