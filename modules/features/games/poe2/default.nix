{
  # Companion tools for Path of Exile 2. The game itself comes from Steam.
  flake.nixosModules.poe2 =
    { pkgs, ... }:
    {
      key = "poe2";

      environment.systemPackages = [
        # build planner, covers both PoE 1 and 2
        pkgs.rusty-path-of-building

        # Price checking overlay, not in nixpkgs. Modelled on nixpkgs'
        # awakened-poe-trade, which it is a fork of.
        # The game has to run in windowed (fullscreen) mode, upstream does not
        # support exclusive fullscreen.
        (pkgs.appimageTools.wrapType2 (finalAttrs: {
          pname = "exiled-exchange-2";
          version = "1.0.106";

          src = pkgs.fetchurl {
            url = "https://github.com/Kvan7/Exiled-Exchange-2/releases/download/v${finalAttrs.version}/Exiled-Exchange-2-${finalAttrs.version}.AppImage";
            hash = "sha256-+5SgXTn1NyaOItVq32vJT//FfWYeVjZg04TYSq/xVCk=";
          };

          extraPkgs = _: [
            pkgs.libxtst
            pkgs.libxt
          ];

          extraInstallCommands = ''
            install -Dm444 ${finalAttrs.contents}/exiled-exchange-2.desktop -t $out/share/applications
            cp -a ${finalAttrs.contents}/usr/share/icons $out/share

            substituteInPlace $out/share/applications/exiled-exchange-2.desktop \
              --replace-fail 'Exec=AppRun' 'Exec=exiled-exchange-2' \
              --replace-fail 'Categories=Utility;' 'Categories=Game;'
          '';

          meta.mainProgram = "exiled-exchange-2";
        }))
      ];
    };
}
