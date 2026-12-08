{
  flake.homeModules.libreoffice =
    { pkgs, ... }:
    {
      key = "libreoffice";
      programs.libreoffice = {
        enable = true;
        # libre office for kde
        package = pkgs.libreoffice-qt;
      };
    };
}
