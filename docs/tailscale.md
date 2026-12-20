# Tailscale

The `tailscale` module installs and starts `tailscaled`. It opens the WireGuard
port and trusts `tailscale0`. Signing a machine into the tailnet is a one-time
manual step, because no auth key is kept in the repo.

## Adding a machine

1. Rebuild with the `tailscale` module imported. The `headless` role already
   imports it.
2. Sign in:

   ```sh
   sudo tailscale up
   ```

   Open the printed URL and approve the machine.
3. For servers, open the [admin console](https://login.tailscale.com/admin/machines)
   and choose the machine's `…` menu → **Disable key expiry**. Otherwise it drops
   off the tailnet after 180 days, and a headless machine can't be signed in
   again remotely.
4. Check it:

   ```sh
   tailscale status
   ssh umiko@<hostname>   # MagicDNS name, or the 100.x address from `tailscale status`
   ```

## Mullvad

While the Mullvad app is connected, its firewall blocks Tailscale traffic and
it takes over DNS. On a machine that runs both (gold-ship, tokai-teio),
**disconnect Mullvad before using Tailscale**. Also turn off "Block connections
without VPN" (lockdown mode) if it is on:

```sh
mullvad disconnect
mullvad lockdown-mode get   # must say off
```

Connect Mullvad again when you're done.

## Testing from outside the LAN

Put the laptop on a phone hotspot, then check that `ssh umiko@<hostname>` still
works. `tailscale ping <hostname>` shows whether the connection is direct or
goes through a DERP relay.
