# nixos-private, a private repo with two parts:
#
# - default.nix: plain values (IP addresses, SSH keys), available as
#   `config.private` here.
# - modules/: flake-parts modules written like the ones in this repo, loaded
#   alongside them. They can define `flake.nixosModules.*` and use everything
#   defined here, for services that shouldn't be in the public repo. Hosts
#   import them through `private-services-<host>`.
#
# Kept out of GitHub only: the modules still end up in the Nix store of every
# machine that builds them. Secrets belong in sops either way.
{ inputs, lib, ... }:
let
  privateModules = inputs.private + "/modules";
in
{
  imports = lib.optional (builtins.pathExists privateModules) (inputs.import-tree privateModules);

  options.private = lib.mkOption {
    type = lib.types.raw;
    readOnly = true;
  };

  config = {
    flake-file.inputs.private = {
      url = "git+ssh://git@github.com/umiko/nixos-private";
      flake = false;
    };
    private = import inputs.private;
  };
}
