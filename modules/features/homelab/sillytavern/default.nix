# SillyTavern, a chat frontend for characters and stories, on
# http://<host>:8000 (LAN and Tailscale). It brings no model of its own: it
# talks to a server like llama-cpp, chosen in its web UI.
#
# It has no login. Instead it only answers to the address ranges below, and
# only under the host names below.
#
# Characters, chats and settings are in /var/lib/SillyTavern/data. The
# server's own settings are the ones here; config.yaml is a link to them.
{ config, ... }:
let
  flakeModules = config.flake.nixosModules;
in
{
  flake.nixosModules.sillytavern =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.sillytavern;
      app = "${cfg.package}/lib/node_modules/sillytavern";
      port = 8000;
      settings = {
        inherit port;
        listen = true;
        whitelistMode = true;
        whitelist = [
          "127.0.0.1"
          "::1"
          # LAN
          "10.0.0.0/8"
          # Tailscale
          "100.64.0.0/10"
        ];
        whitelistDockerHosts = false;
        # Keeps websites from reaching it through a DNS name of their own that
        # points here
        hostWhitelist = {
          enabled = true;
          hosts = [
            config.networking.hostName
            "${config.networking.hostName}.arpa"
            ".ts.net"
          ];
        };
        browserLaunch.enabled = false;
      };
    in
    {
      key = "sillytavern";
      imports = [ flakeModules.sandbox ];

      networking.firewall.allowedTCPPorts = [ port ];

      services.sillytavern = {
        enable = true;
        # Its default config with the settings above merged in: it wants every
        # key present, and would otherwise try to add them to the file. (The
        # module's own options become command-line flags, where `false` turns
        # into an empty string.)
        configFile = toString (
          pkgs.runCommand "sillytavern-config.yaml" { nativeBuildInputs = [ pkgs.yq-go ]; } ''
            yq eval-all '. as $item ireduce ({}; . * $item)' \
              ${app}/default/config.yaml \
              ${pkgs.writeText "sillytavern-settings.json" (builtins.toJSON settings)} > $out
          ''
        );
      };

      # Pinned, so the state keeps its owner on a new machine
      users.users.sillytavern.uid = 13013;
      users.groups.sillytavern.gid = 13013;

      # No MemoryDenyWriteExecute: Node's JIT needs it
      systemd.services.sillytavern = {
        sandbox = true;
        serviceConfig = {
          UMask = "0077";
          NoExecPaths = [
            "/var/lib/SillyTavern"
            # Where the module mounts the installed extensions
            "${app}/public/scripts/extensions/third-party"
          ];
        };
      };
    };
}
