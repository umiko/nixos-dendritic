# docs

Fixes and workarounds that can't be enforced through the NixOS config, such as
Steam launch options, in-app settings, or steps to repeat after a rebuild.

- [VTOL VR Mod Loader](vtol-vr-mod-loader.md): the launch button crashes, so start the game from Steam with doorstop enabled
- [Steam VR after a rebuild](steam-vr-after-rebuild.md): restart Steam, or Proton VR games fail to load xrizer
- [Non-VR Proton games crash in xrizer](proton-xrizer-panic-non-vr.md): Proton Experimental crashes non-VR games while WiVRn is stopped, so use Proton stable or start WiVRn
- [VRChat video players](vrchat-video-players.md): YouTube links fail because VRChat's bundled yt-dlp is out of date, so replace it with the latest release
- [Proton prefix mixing](proton-prefix-mixing.md): crashes after switching Proton versions, so rebuild the prefix and keep the game's settings
- [Tailscale](tailscale.md): signing a machine into the tailnet, key expiry, using it alongside Mullvad
- [VPN confinement](vpn-confinement.md): Mullvad WireGuard config in sops, checking the exit IP with ipinfo.io, confining a service
- [oguri-cap](oguri-cap.md): deploying to it, the hand-set ZFS permissions on the NFS share, and reinstalling its system disk
- [Workarounds](workarounds.md): pins and overrides to check after `nix flake update`, and workarounds waiting on upstream
