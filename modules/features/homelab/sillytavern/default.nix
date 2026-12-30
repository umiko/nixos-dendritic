# SillyTavern, a chat frontend for characters and stories, on
# http://<host>:8000 (LAN and Tailscale). It brings no model of its own: it
# talks to a server like llama-cpp, chosen in its web UI.
#
# It has no login. Instead it only answers to the address ranges below, and
# only under the host names below.
#
# Characters, chats and settings are in /var/lib/SillyTavern/data. The
# server's own settings are the ones here; config.yaml is a link to them.
#
# What is set in the web UI (connections, templates, ...) is in
# data/default-user/settings.json, which SillyTavern rewrites itself. A host
# declares keys of it in `services.sillytavern.userSettings` and `template`.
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
      # The declared part of settings.json: userSettings plus the template,
      # whose files hold the same keys except for the name
      userSettings =
        pkgs.runCommand "sillytavern-user-settings.json" { nativeBuildInputs = [ pkgs.jq ]; }
          (
            if cfg.template == null then
              "cp ${userSettingsFile} $out"
            else
              ''
                jq \
                  --slurpfile context "${app}/default/content/presets/context/${cfg.template}.json" \
                  --slurpfile instruct "${app}/default/content/presets/instruct/${cfg.template}.json" \
                  'def preset: .[0] | .preset = .name | del(.name);
                  {power_user: {
                    context: ($context | preset),
                    instruct: ($instruct | preset | .enabled = true)
                  }} * .' ${userSettingsFile} > $out
              ''
          );
      userSettingsFile = pkgs.writeText "sillytavern-user-settings.json" (
        builtins.toJSON cfg.userSettings
      );
    in
    {
      key = "sillytavern";
      imports = [ flakeModules.sandbox ];

      options.services.sillytavern.template = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "ChatML";
        description = ''
          Context and instruct template for Text Completion, by the name of one
          that comes with SillyTavern. Applied like `userSettings`.
        '';
      };
      options.services.sillytavern.userSettings = lib.mkOption {
        type = (pkgs.formats.json { }).type;
        default = { };
        description = ''
          Merged into the default user's settings.json at every start. These
          keys win over what was set in the web UI, all others are kept. A
          page left open during a restart can save its old values over them
          until the next one.
        '';
      };

      config = {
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
          # Starts from SillyTavern's own defaults if there is no file yet
          preStart = ''
            file=/var/lib/SillyTavern/data/default-user/settings.json
            mkdir -p "$(dirname "$file")"
            [ -e "$file" ] || cat ${app}/default/content/settings.json > "$file"
            ${lib.getExe pkgs.jq} -s '.[0] * .[1]' "$file" ${userSettings} > "$file.new"
            mv "$file.new" "$file"
          '';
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
    };
}
