{ inputs, ... }:
{
  flake-file.inputs.helium = {
    url = "github:AlvaroParker/helium-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.homeModules.helium =
    { pkgs, ... }:
    {
      key = "helium";
      home.packages = [
        # Its bubblewrap sandbox bind-mounts every top-level host directory,
        # including /mnt. With the NAS unreachable, that bind failed on the
        # automount and Helium exited on launch.
        #
        # --not-a-security-boundary makes bwrap warn and skip a submount it can't
        # remount instead of aborting. The FHS sandbox already shares /home, /run
        # and the rest of the host, so it never was a security boundary.
        (inputs.helium.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs {
          extraBwrapArgs = [ "--not-a-security-boundary" ];
        })
      ];
    };
}
