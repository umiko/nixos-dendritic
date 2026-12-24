# VPN confinement

The `vpn-confinement` module (on oguri-cap) creates a network namespace called
`vpn` whose only way out is a WireGuard tunnel to Mullvad. Services put into
it can't reach the internet any other way, also when the tunnel is down. The
rest of the host doesn't use the VPN. It's separate from the Mullvad app on the
desktops, which isn't installed on oguri-cap.

## Adding the WireGuard config

Done once, and again for a new key or another server. The deploy fails until
the secret exists: sops-nix checks at build time that the key named in
`modules/hosts/oguri-cap/default.nix` (`sops.secrets.vpn-wireguard.key`, now
`mullvad-config-merry-bat`, after the device name Mullvad gave the key) is in `secrets/oguri-cap.yaml`.

1. On mullvad.net, open the account's **WireGuard configuration** page, choose
   **Linux**, generate a key and pick one server, then download the `.conf`.
   Each key counts as one of the account's 5 devices.
2. Check that the file has a `DNS =` line (Mullvad's is `10.64.0.1`). The
   namespace refuses to start without one, so names can't be resolved outside
   the tunnel.
3. Put the whole file into the sops file, under that key:

   ```sh
   sops secrets/oguri-cap.yaml
   ```

   ```yaml
   mullvad-config-merry-bat: |
     [Interface]
     PrivateKey = ...
     Address = 10.x.x.x/32,fc00:bbbb:bbbb:bb01::x:xxxx/128
     DNS = 10.64.0.1

     [Peer]
     PublicKey = ...
     AllowedIPs = 0.0.0.0/0,::0/0
     Endpoint = x.x.x.x:51820
   ```

4. Deploy (see [oguri-cap](oguri-cap.md#deploying)), and delete the downloaded
   `.conf`.

## Checking it

On oguri-cap, compare what ipinfo.io sees from the host and from the
namespace:

```sh
curl -s https://ipinfo.io/json                              # the home connection
sudo systemctl start vpn-ipcheck
journalctl -u vpn-ipcheck -n 30 -o cat                      # should be a Mullvad server
vpntunnel vpn curl -s https://ipinfo.io/json                # the same, as umiko
```

`vpn-ipcheck` also asks `am.i.mullvad.net`, which says
`"mullvad_exit_ip": true` when the traffic goes through Mullvad.

Kill switch: take the tunnel down and check that nothing gets out, then bring
it back:

```sh
sudo ip -n vpn link set vpn0 down
vpntunnel vpn curl -sS --max-time 5 https://ipinfo.io/json  # must fail, not show the home IP
vpntunnel vpn curl -sS --max-time 5 http://1.1.1.1         # the same without DNS
sudo ip -n vpn link set vpn0 up
sudo systemctl reload vpn.service
```

The first curl fails with "Could not resolve host", the second with "Network is
unreachable" or a timeout. Any answer with the home IP is a leak.

Taking `vpn0` down deletes the namespace's routes through it, and bringing it
up again doesn't restore them. `vpn.service` adds them, and its reload adds
what's missing without restarting the confined services. Restarting
`vpn-tunnel.service` doesn't help: it only configures the peer.

Other useful commands:

```sh
sudo ip netns exec vpn wg show                     # handshake, transfer
systemctl status vpn.service vpn-tunnel.service    # namespace and tunnel
sudo ip netns exec vpn iptables -vnL OUTPUT        # kill switch counters
```

## Confining a service

```nix
systemd.services.<name>.vpnConfinement = {
  enable = true;
  vpnNamespace = "vpn";
};
```

A web UI inside the namespace isn't reachable from the LAN by default. Map its
port and allow the clients in, in the service's module:

```nix
vpnNamespaces.vpn = {
  portMappings = [ 8080 ];
  allowedIngress = [ "<client subnet>" "100.64.0.0/10" ];  # 100.64.0.0/10: Tailscale
};
```

From the host itself it's at `192.168.15.1:<port>`, the namespace's address.
