{ inputs, ... }:
{
  # Upstream's repo as plain source; `nix flake update` moves it to the latest
  # commit on main. _package.nix builds it.
  flake-file.inputs.jellium = {
    url = "github:andrewrabert/jellium-desktop";
    flake = false;
  };

  flake.homeModules.jellium =
    { pkgs, ... }:
    {
      key = "jellium";
      home.packages = [ (pkgs.callPackage ./_package.nix { src = inputs.jellium; }) ];
    };
}
