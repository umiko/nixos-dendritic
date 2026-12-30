# Gives a web service its own machine name on the tailnet, so that it can be
# shared with other people without sharing the server it runs on:
#
#   tailnetShares.<name> = {
#     target = "http://<LAN address>:<port>";
#     address = "192.168.16.x";
#   };
#
# serves the target as https://<name>.<tailnet>.ts.net. Tailscale Serve handles
# HTTPS and the certificate. The target can be on another machine; the way there
# is plain HTTP. The host also sets networking.nat.externalInterface.
#
# Each one is a container `ts-<name>` that runs nothing but its own tailscaled.
# Unlike the service containers it has a private network, and has to:
# without a TUN device tailscaled passes every incoming port on to localhost,
# which on the host's network would be all of the host's services. In here,
# localhost is empty, and Serve's port 443 is all there is to reach.
#
# Signing in is a manual step per name, once the tag is in the tailnet policy:
#
#   sudo nixos-container run ts-<name> -- tailscale up --advertise-tags=tag:friends
top@{ ... }:
{
  flake.nixosModules.tailnet-share =
    { config, lib, ... }:
    let
      cfg = config.tailnetShares;
      # The host's end of every container's virtual cable
      hostAddress = "192.168.16.1";
      hostStateVersion = config.system.stateVersion;
    in
    {
      key = "tailnet-share";

      options.tailnetShares = lib.mkOption {
        default = { };
        description = "Web services that get their own machine on the tailnet.";
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              target = lib.mkOption {
                type = lib.types.str;
                description = "URL of the service, as reachable from the LAN.";
              };
              address = lib.mkOption {
                type = lib.types.str;
                description = "The container's own address, unique, in 192.168.16.0/24.";
              };
            };
          }
        );
      };

      config = lib.mkIf (cfg != { }) {
        containers = lib.mapAttrs' (
          name: share:
          lib.nameValuePair "ts-${name}" {
            autoStart = true;
            privateNetwork = true;
            inherit hostAddress;
            localAddress = share.address;

            # The machine's identity on the tailnet and its certificate
            bindMounts."/var/lib/tailscale" = {
              hostPath = "/var/lib/tailnet-share/${name}";
              isReadOnly = false;
            };

            config =
              { config, pkgs, ... }:
              {
                # Becomes the name on the tailnet
                networking.hostName = name;
                networking.resolvconf.enable = false;
                environment.etc."resolv.conf".text = "nameserver ${top.config.private.networking.homelab.dns}\n";

                services.tailscale = {
                  enable = true;
                  interfaceName = "userspace-networking";
                };

                # Fails and retries until the machine is signed in and HTTPS is
                # enabled for the tailnet
                systemd.services.tailscale-share = {
                  description = "Serve ${name} on the tailnet";
                  wantedBy = [ "multi-user.target" ];
                  after = [ "tailscaled.service" ];
                  requires = [ "tailscaled.service" ];
                  path = [
                    config.services.tailscale.package
                    pkgs.jq
                  ];
                  serviceConfig = {
                    Type = "oneshot";
                    RemainAfterExit = true;
                    Restart = "on-failure";
                    RestartSec = 30;
                  };
                  script = ''
                    state=$(tailscale status --json | jq -r .BackendState)
                    if [ "$state" != Running ]; then
                      echo "Not signed in to Tailscale yet ($state)"
                      exit 1
                    fi
                    timeout 60 tailscale serve --bg --https=443 ${share.target}
                  '';
                };

                system.stateVersion = hostStateVersion;
              };
          }
        ) cfg;

        # Their way out: to the services, Tailscale's servers and peers. Only
        # through the LAN, not through the host's own tailscale0.
        assertions = [
          {
            assertion = config.networking.nat.externalInterface != null;
            message = "tailnetShares needs networking.nat.externalInterface.";
          }
        ];
        networking.nat = {
          enable = true;
          internalInterfaces = map (name: "ve-ts-${name}") (lib.attrNames cfg);
        };
        networking.networkmanager.unmanaged = [ "interface-name:ve-*" ];

        systemd.tmpfiles.settings.tailnet-share = lib.mapAttrs' (
          name: _: lib.nameValuePair "/var/lib/tailnet-share/${name}" { d.mode = "0700"; }
        ) cfg;
      };
    };
}
