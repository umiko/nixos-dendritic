{ inputs, lib, ... }:
{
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
