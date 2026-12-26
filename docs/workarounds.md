# Workarounds

Workarounds, pins and overrides in this config that can break or become unnecessary with updates. Go through **Check after updates** after a `nix flake update`. Remove an entry when its workaround is gone.

## Check after updates

- **Jellyfin: overrides on nixpkgs' `services.jellyfin`** (`modules/features/homelab/jellyfin/default.nix`). `mkForce` on `ProtectSystem`, `PrivateDevices` and `UMask`.
  - *Check:* `systemd-analyze security jellyfin` should still be about 1.2, plugins still load, and a transcode still uses the GPU.
- **NoExecPaths and separate mounts** (jellyfin, immich, the common sandbox in `modules/features/homelab/sandbox/default.nix`). `NoExecPaths = [ "/" ]` doesn't reach other mounts: ZFS datasets (`/pool/media`, `/mnt/stacks`), `BindPaths` targets, and a service's own state, cache and runtime folders (systemd mounts those separately). Each has to be listed; the common sandbox covers `/tmp` and `/var/tmp`. When a service gets a new writable path or bind mount, add it there too. Jellyfin still lacks its state folders and doesn't use the common sandbox yet.
- **Immich: overrides on nixpkgs' `services.immich`** (`modules/features/homelab/immich/default.nix`).
  - `PrivateDevices = mkForce true`: the module turns it off when `accelerationDevices` is set; the render node is bound in instead.
  - `systemd.tmpfiles.settings.immich = mkForce { }`: the module chmods the media folder to 0700, which cuts off the `nfs-access` ACL (and with it access over NFS).
  - No `MemoryDenyWriteExecute`: Node's and OpenVINO's JIT need writable executable memory.
  - *Check:* `systemd-analyze security immich-server` (inside the container: `nixos-container run immich -- …`) should still be about 1.2, uploads and thumbnails still work, and during a Smart Search job the GPU's compute engine is busy (nvtop, or `idle_residency_ms` under `/sys/class/drm/card*/device/tile0/gt0/gtidle/`). If the tmpfiles override is dropped upstream, check `getfacl /pool/media/immich` still lists `group:nfs-access`.
- **Immich: database restore as the postgres superuser**. Immich's own restore in the UI fails on NixOS: it runs as the `immich` database user, which can't create the `earthdistance` extension. Restore from a dump in `/pool/media/immich/backups/` instead (inside the container: `sudo nixos-container root-login immich`):
  ```sh
  systemctl stop immich-server
  runuser -u postgres -- dropdb immich
  runuser -u postgres -- createdb -O immich immich
  gzip -dc <dump>.sql.gz \
    | sed -E '/FROM stdin;$/,/^\\\.$/!s/OWNER TO [^;]+;/OWNER TO "immich";/' \
    | runuser -u postgres -- psql -q --single-transaction -v ON_ERROR_STOP=on immich
  systemctl restart postgresql-setup
  systemctl start immich-server
  ```
  The `sed` hands every object to `immich` but leaves table data alone. Last used 2026-12-26 for the migration from Docker (8,052 assets; Immich rewrote the old `/data` paths itself).
  - *Drop when:* Immich's UI restore works on NixOS (it would need to run as a superuser, or nixpkgs creates the extensions beforehand).
- **Jellium: CEF pin** (`modules/features/software/jellium/_package.nix`). When upstream moves to a new CEF release, evaluation stops with a message. Update `cefVersion`, `cefGitRevision`, `cefChromiumVersion` and the archive hash (from https://cef-builds.spotifycdn.com/index.json, linux64 "minimal").
- **ALCOM: aws-lc added by hand** (`modules/features/games/mods/vrchat/default.nix`). nixpkgs' cargo hook forces `AWS_LC_SYS_USE_SYSTEM=1`, but the package doesn't list aws-lc.
  - *Drop when:* nixpkgs' `alcom` has aws-lc in its build inputs.
- **tokai-teio: `legacy_580` NVIDIA driver, kernel pinned to `linuxPackages_7_3`** (`modules/hosts/tokai-teio/default.nix`). Legacy drivers fall behind new kernels: 580.196.07 doesn't build against 7.4 (2026-12-26). The host normally runs `linuxPackages_latest`.
  - *Drop when:* `nix build .#nixosConfigurations.tokai-teio.config.system.build.toplevel` succeeds with `linuxPackages_latest` again; then switch back.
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
