{ config, inputs, ... }:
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
          extraBwrapArgs = [
            "--not-a-security-boundary"
            # Bookmarks as a Chromium policy: a read-only "Homelab" folder next to
            # the ones added by hand. Mounted here because the sandbox has its
            # own /etc and doesn't show the host's /etc/chromium.
            "--ro-bind ${
              pkgs.writeTextDir "managed/bookmarks.json" (
                builtins.toJSON {
                  ManagedBookmarks = [
                    { toplevel_name = "Homelab"; }
                    {
                      name = "Jellyfin";
                      url = "http://oguri-cap:8096";
                    }
                    {
                      name = "Immich";
                      url = "http://oguri-cap:2283";
                    }
                    {
                      name = "AI";
                      children = [
                        {
                          name = "llama.cpp";
                          url = "http://symboli-rudolf:8080";
                        }
                        {
                          name = "SillyTavern";
                          url = "http://symboli-rudolf:8000";
                        }
                        {
                          name = "ComfyUI";
                          url = "http://oguri-cap:8188";
                        }
                      ];
                    }
                  ]
                  ++ config.private.bookmarks;
                }
              )
            } /etc/chromium/policies"
          ];
        })
      ];
    };
}
