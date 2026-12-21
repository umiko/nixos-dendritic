# Declarative partitioning with disko. A host imports this and describes its
# disks in disko.devices; nixos-anywhere uses that to partition at install time,
# and the same description generates the host's fileSystems.
{ inputs, ... }:
{
  flake-file.inputs.disko = {
    url = "github:nix-community/disko";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.nixosModules.disko = {
    key = "disko";
    imports = [ inputs.disko.nixosModules.disko ];
  };
}
