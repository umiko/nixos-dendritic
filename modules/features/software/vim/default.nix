{
  flake.nixosModules.vim = {
    key = "vim";
    programs.vim = {
      enable = true;
      defaultEditor = true;
    };
  };
}
