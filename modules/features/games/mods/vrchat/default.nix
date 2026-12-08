{ config, ... }: {
  # Avatar/world creation tooling for VRChat: ALCOM (the open-source VRChat
  # Creator Companion replacement) and Blender. Unity itself comes from
  # unity.nix, which this file imports.
  flake.nixosModules.mods-vrchat =
    { pkgs, lib, ... }:
    let
      # nixpkgs' cargo setup hook forces AWS_LC_SYS_USE_SYSTEM=1, but the alcom
      # package doesn't list aws-lc, so aws-lc-sys panics during the build.
      # Remove once nixpkgs adds it upstream.
      alcom = pkgs.alcom.overrideAttrs (old: {
        buildInputs = old.buildInputs ++ [ pkgs.aws-lc ];
      });

      # ALCOM reads Unity Hub's config to find the editor, then executes that path
      # directly. Hub installs editors as generic-Linux binaries into $HOME, which
      # NixOS cannot run ("Could not start dynamically linked executable"). Unity
      # Hub itself is unaffected: nixpkgs runs it inside a bubblewrap FHS sandbox,
      # and editors it opens are its children, so they inherit that sandbox. ALCOM
      # launches from outside it.
      #
      # Fix: start ALCOM inside the same sandbox, so everything it spawns is a
      # descendant and the editor gets the environment Hub would have given it.
      # Confirmed working — opening a project from ALCOM now starts the editor,
      # which it did not do before.
      #
      # Preferred over the widely circulated alternative (swapping the editor binary
      # for an FHS wrapper script via a home-manager activation script), which
      # mutates $HOME imperatively and must be redone per editor version. This is
      # declarative and version-agnostic — though only 2022.3.22f1 has been tried.
      # This mirrors how nixpkgs' own unityhub launches its binary through fhsEnv.

      alcom-fhs = pkgs.symlinkJoin {
        name = "alcom-fhs-${alcom.version}";
        paths = [ alcom ];
        nativeBuildInputs = [ pkgs.makeBinaryWrapper ];

        # symlinkJoin has no way to exclude a path, so anything that needs changing
        # is removed from the join and rebuilt in place: the entrypoint becomes a
        # wrapper that re-execs ALCOM inside the sandbox.
        # The name has to stay "ALCOM": the desktop entry shipped by the package is
        # `Exec=ALCOM`, resolved from PATH.
        #
        # Upstream's desktop entry has an empty `Categories=`, so it matches no
        # section of the XDG menu and never reaches the Plasma application
        # launcher. KRunner still finds it, because its services runner queries
        # desktop entries directly instead of going through the menu.
        postBuild = ''
          rm $out/bin/ALCOM
          makeWrapper ${pkgs.unityhub.fhsEnv}/bin/unityhub-fhs-env $out/bin/ALCOM \
            --add-flags ${lib.getExe alcom} \
            --argv0 ALCOM

          rm $out/share/applications/ALCOM.desktop
          sed 's/^Categories=$/Categories=Development;/' \
            ${alcom}/share/applications/ALCOM.desktop \
            > $out/share/applications/ALCOM.desktop
        '';

        # symlinkJoin drops these; keep them so the wrapper still describes itself.
        inherit (alcom) meta;
        passthru.unwrapped = alcom;
      };
    in
    {
      key = "mods-vrchat";

      imports = [
        config.flake.nixosModules.unity
      ];

      environment.systemPackages = [
        alcom-fhs
        pkgs.blender
      ];
    };

}
