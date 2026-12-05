# The workaround that keeps the homelab subnet reachable while
# the Mullvad VPN is connected. (See https://github.com/mullvad/mullvadvpn-app/issues/6219)
#
# The workaround is a declarative NetworkManager keyfile profile for the LAN
# interface. The profile keeps DHCP exactly as the default auto-profile does,
# and simply pins one static route on top. NetworkManager owns the route and
# reinstalls it into the main table on every activation, so it survives
# reconnects, DHCP renewals, and reboots.
#
# The profile is host-agnostic: it does not name a NIC. Instead it declares
# itself compatible with any wired device whose name matches one of
# `interfacePatterns` ("en*" covers every predictable name the kernel hands out
# for on-board and PCIe NICs). A new host only has to import this file.
#
# This covers wired hosts only — a Wi-Fi profile would need a concrete SSID, so
# there is no wildcard equivalent for wireless links.
#
# If a host has more than one wired NIC and the profile would land on the wrong
# one, pin it explicitly in that host's own configuration:
{
  config,
  ...
}:
let
  homelab = config.private.networking.homelab;
  mullvad = config.flake.nixosModules.mullvad;
in
{
  flake.nixosModules.mullvad-homelab-fix =
    { config, lib, ... }:
    let
      cfg = config.homelab.lanRoute;
      profileName = "${config.networking.hostName}-homelab-access";
    in
    {
      imports = [
        mullvad
      ];

      options.homelab.lanRoute = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Pin a static route to the homelab subnet on the LAN interface.";
        };

        gateway = lib.mkOption {
          type = lib.types.str;
          default = homelab.gateway;
          description = "Router doing the inter-subnet routing.";
        };

        subnet = lib.mkOption {
          type = lib.types.str;
          default = homelab.subnet;
          description = "Subnet to reach through the gateway.";
        };

        interface = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "enp14s0";
          description = ''
            LAN NIC to bind the profile to. The default (null) binds to no
            particular NIC and lets NetworkManager pick any wired device matching
            `interfacePatterns`, which is what makes the profile portable between
            hosts. Set this only when a host has several wired NICs.
          '';
        };

        interfacePatterns = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [
            "en*"
            "eth*"
          ];
          description = ''
            Shell wildcard patterns for the wired devices this profile may attach
            to. Only used when `interface` is null.
          '';
        };
      };

      config = {
        networking.networkmanager.ensureProfiles.profiles = lib.mkIf cfg.enable {
          ${profileName} = {
            connection = {
              id = profileName;
              type = "ethernet";
              autoconnect = true;
              # Higher priority than the implicit auto-profile so this one wins.
              autoconnect-priority = 10;
            }
            # Only pin a NIC when the host asked for one; otherwise leaving
            # interface-name unset lets the profile attach to any ethernet device.
            // lib.optionalAttrs (cfg.interface != null) { interface-name = cfg.interface; };

            # Narrow the wildcard down to real wired NICs. Dropped from the
            # keyfile when a NIC was pinned above.
            match = lib.optionalAttrs (cfg.interface == null) {
              interface-name = lib.concatStringsSep ";" cfg.interfacePatterns;
            };

            ipv4 = {
              # Same behaviour as the default auto-profile: address via DHCP.
              method = "auto";
              # Pin the static route to the server subnet.
              routes1 = "${cfg.subnet},${cfg.gateway}";
            };

            ipv6.method = "auto";
          };
        };
      };
    };
}
