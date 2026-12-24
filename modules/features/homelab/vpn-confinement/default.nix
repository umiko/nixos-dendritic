# VPN-Confinement: runs chosen systemd services in a network namespace whose
# only way out is a WireGuard tunnel to Mullvad. If the tunnel goes down, the
# services lose their connection instead of falling back to the host's own
# connection. The rest of the host stays off the VPN, so LAN discovery, NFS and
# Tailscale keep working, unlike with the Mullvad app's system-wide tunnel.
#
# The namespace is called `vpn`. To confine a service:
#
#   systemd.services.<name>.vpnConfinement = {
#     enable = true;
#     vpnNamespace = "vpn";
#   };
#
# Setup and checks are in docs/vpn-confinement.md. `checks.<system>.vpn-confinement`
# is a VM test of this module, see _test.nix:
#
#   nix build .#checks.x86_64-linux.vpn-confinement -L
{ inputs, config, ... }:
let
  vpnConfinement = config.flake.nixosModules.vpn-confinement;
  sops = config.flake.nixosModules.sops;
in
{
  flake-file.inputs.vpn-confinement.url = "github:Maroka-chan/VPN-Confinement";

  flake.nixosModules.vpn-confinement =
    { config, lib, pkgs, ... }:
    {
      key = "vpn-confinement";
      imports = [ inputs.vpn-confinement.nixosModules.default ];

      # A whole wg-quick config from Mullvad's config generator, from the
      # host's default sops file. Readable by root only.
      sops.secrets.vpn-wireguard = { };

      vpnNamespaces.vpn = {
        enable = true;
        wireguardConfigFile = lib.mkDefault config.sops.secrets.vpn-wireguard.path;
        # Who may reach confined services (allowedIngress) and on which ports
        # (portMappings) is up to the services, so they are set where a service
        # is confined.
      };

      # `vpntunnel vpn <command>` runs a command in the namespace, also as a
      # normal user
      programs.vpntunnel.enable = true;

      # `wg show` for the tunnel: sudo ip netns exec vpn wg show
      environment.systemPackages = [ pkgs.wireguard-tools ];

      # Asks from inside the namespace which IP the internet sees. Not started
      # at boot: `sudo systemctl start vpn-ipcheck`, then
      # `journalctl -u vpn-ipcheck -n 30`.
      systemd.services.vpn-ipcheck = {
        description = "Show the public IP seen from the VPN namespace";
        vpnConfinement = {
          enable = true;
          vpnNamespace = "vpn";
        };
        environment.URLS = "https://ipinfo.io/json https://am.i.mullvad.net/json";
        serviceConfig = {
          Type = "oneshot";
          DynamicUser = true;
        };
        script = ''
          for url in $URLS; do
            echo "== $url"
            ${pkgs.curl}/bin/curl -sS --max-time 15 "$url"
            echo
          done
        '';
      };
    };

  perSystem =
    { pkgs, ... }:
    {
      checks.vpn-confinement = pkgs.testers.runNixOSTest (
        import ./_test.nix { inherit vpnConfinement sops; }
      );
    };
}
