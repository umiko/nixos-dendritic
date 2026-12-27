# Tailscale as a plain transport into the tailnet: SSH still goes through
# openssh and its keys, not Tailscale SSH. Logging a machine in is a manual
# step, see the Tailscale note in Obsidian (Projects/NixOS).
{
  flake.nixosModules.tailscale = {
    key = "tailscale";
    services.tailscale = {
      enable = true;
      # Opens the WireGuard UDP port so peers can connect directly instead of
      # falling back to DERP relays.
      openFirewall = true;
    };

    # Anything reaching the machine over the tailnet already passed Tailscale's
    # authentication, so don't filter it a second time.
    networking.firewall.trustedInterfaces = [ "tailscale0" ];
  };
}
