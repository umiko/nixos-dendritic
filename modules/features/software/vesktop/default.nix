{
  flake.homeModules.vesktop =
    {
      config,
      lib,
      osConfig ? { },
      pkgs,
      ...
    }:
    {
      key = "vesktop";
      programs.vesktop = {
        enable = true;
      };

      # Vesktop's in-app "Start With System" autostarts the bare electron binary in libexec,
      # skipping the nixpkgs wrapper (ozone/wayland flags, XDG_DATA_DIRS, sandbox), and that
      # dies on SIGILL. Start the wrapper from a user unit instead; leave the in-app toggle off.
      systemd.user.services.vesktop = {
        Unit = {
          Description = "Vesktop";
          After = [ "graphical-session.target" ];
          PartOf = [ "graphical-session.target" ];
        };
        Service = {
          # if mullvad is used, exclude vesktop from it to dodge failing connections.
          # Must be the setuid wrapper: the bare binary can't write the cgroup as a normal user.
          ExecStart =
            lib.optionalString (
              (osConfig.services.mullvad-vpn.enable or false)
              && (osConfig.services.mullvad-vpn.enableExcludeWrapper or false)
            ) "/run/wrappers/bin/mullvad-exclude "
            + "${config.programs.vesktop.package}/bin/vesktop";
          Restart = "on-failure";
          # mullvad-exclude needs mullvad-daemon's cgroup to already exist, so retries have to
          # outlast a slow daemon start; the default 100ms would hit systemd's start-limit first.
          RestartSec = 5;
        };
        Install = {
          WantedBy = [ "graphical-session.target" ];
        };
      };
    };
}
