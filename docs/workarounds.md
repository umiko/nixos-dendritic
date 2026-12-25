# Workarounds

Workarounds, pins and overrides in this config that can break or become unnecessary with updates. Go through **Check after updates** after a `nix flake update`. Remove an entry when its workaround is gone.

## Check after updates

- **Jellyfin: overrides on nixpkgs' `services.jellyfin`** (`modules/features/homelab/jellyfin/default.nix`). `mkForce` on `ProtectSystem`, `PrivateDevices` and `UMask`.
  - *Check:* `systemd-analyze security jellyfin` should still be about 1.2, plugins still load, and a transcode still uses the GPU.
- **NoExecPaths and bind mounts** (jellyfin). `NoExecPaths = [ "/" ]` doesn't apply to `BindPaths` targets, so every bind target has to be listed separately. When adding a bind mount to a service, add it there too.
- **Jellium: CEF pin** (`modules/features/software/jellium/_package.nix`). When upstream moves to a new CEF release, evaluation stops with a message. Update `cefVersion`, `cefGitRevision`, `cefChromiumVersion` and the archive hash (from https://cef-builds.spotifycdn.com/index.json, linux64 "minimal").
- **ALCOM: aws-lc added by hand** (`modules/features/games/mods/vrchat/default.nix`). nixpkgs' cargo hook forces `AWS_LC_SYS_USE_SYSTEM=1`, but the package doesn't list aws-lc.
  - *Drop when:* nixpkgs' `alcom` has aws-lc in its build inputs.
- **tokai-teio: `legacy_580` NVIDIA driver on `linuxPackages_latest`** (`modules/hosts/tokai-teio/default.nix`). Legacy drivers fall behind new kernels. If the driver fails to build after an update, pin the kernel (for example `linuxPackages_6_x`) until nixpkgs catches up.
- **t300rs: `hid-tmff2`** (`modules/features/hardware/t300rs`), an out-of-tree kernel module. Can fail to build with a new kernel; same fix as above.
- **VPN-Confinement** (`modules/features/homelab/vpn-confinement`). After updating its input, run `systemctl start vpn-ipcheck` on oguri-cap and check that it shows a Mullvad IP (see [VPN confinement](vpn-confinement.md)).

## Workarounds still being verified

- **gold-ship: ASPM L1 and EEE off on the I226-V NIC** (`modules/features/hardware/intel-i226/default.nix`). The NIC dropped off the bus about every two weeks, last on 2026-10-19. Whether these settings fix it was unknown when they went in. If `journalctl -k -g "PCIe link lost"` stays empty for a few months, they can be considered the fix; if it shows up again, they aren't.
- **oguri-cap: NVMe APST off** (`nvme_core.default_ps_max_latency_us=0`, `modules/hosts/oguri-cap/default.nix`). A WD SN850X dropped off the bus on 2026-11-01 under Proxmox; nothing since. Costs a little idle power.
- **Unity: USB autosuspend off** (`modules/features/software/unity/default.nix`). The only thing that stopped Unity Editor 2022.3.22f1 from hard-freezing the machine, without an understood cause. Worth re-testing with a newer kernel or Unity version.

## Waiting on upstream

- **Mullvad homelab route** (`modules/features/homelab/mullvad-homelab-fix/default.nix`). Keeps the homelab subnet reachable while Mullvad is connected. Drop when https://github.com/mullvad/mullvadvpn-app/issues/6219 is fixed.
- **Helium: `--not-a-security-boundary`** (`modules/features/software/helium/default.nix`). Its bwrap sandbox binds every top-level directory, including `/mnt`, and exited on launch when the NAS automount was unreachable. Drop if Helium stops binding `/mnt` or handles the failure.
- **VR: nixpkgs-xr overlay commented out** (`modules/features/hardware/vr/default.nix`). Without it, the XR packages (wivrn, xrizer, monado, …) are nixos-unstable's older versions. Turn it back on if VR needs newer ones.
