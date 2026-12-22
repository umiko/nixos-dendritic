# oguri-cap

The NAS: NixOS on its own system disk (the one named in
`modules/hosts/oguri-cap/_disko.nix`), with two ZFS pools that outlive any
install: `pool` (encrypted, media at `/pool/media`, shared over NFS) and
`stacks` (app state at `/mnt/stacks`).

## Deploying

From any machine with the repo:

```sh
nixos-rebuild switch --flake .#oguri-cap --target-host oguri-cap --build-host oguri-cap --sudo --ask-sudo-password
```

oguri-cap builds its own system: its Nix only accepts unsigned store paths
from root, and the deploy logs in as umiko, so copying a closure built
elsewhere fails with "lacks a signature by a trusted key".

## Share permissions

Not in the config: set by hand on `pool/media`, and needed again for any new
dataset that gets shared.

TrueNAS granted access through NFSv4 ACLs. Upstream OpenZFS on Linux doesn't
support those (`acltype=nfsv4` behaves like `off`), so only the mode bits
applied, and those were `711` and mostly `root:root` everywhere: the share
mounted, but listing it was "Permission denied". The NFSv4 ACLs are still
stored on disk; POSIX ACLs live in an extended attribute and don't overwrite
them.

Access comes from POSIX ACLs for the `nfs-access` group (gid 13000, the same
on oguri-cap and every client, from the `group-nfs-access` module in
`modules/users/nfs-access.nix`). On oguri-cap:

```sh
sudo zfs set acltype=posix pool/media      # with xattr=sa, already set
sudo zfs inherit aclinherit pool/media     # TrueNAS had passthrough; pool has discard
sudo zfs inherit aclmode pool/media
sudo setfacl -R -m g:nfs-access:rwX -m d:g:nfs-access:rwX /pool/media
```

`rwX` gives folders rwx and files rw; the `d:` entry is the default ACL, so
new files and folders get it too, whatever the creating program's umask.
Owners and mode bits stay as they were.

Why `aclinherit`: with TrueNAS's `passthrough`, files and folders created
over NFS came out as `rwx--x--x`, so the ACL mask was `--x` and nfs-access
could only pass through them (seen 2026-12-21). With `discard` from the pool
they get mask `rw-` (files) and `rwx` (folders). Likely cause, not
confirmed: `passthrough` made ZFS derive the new mode from the leftover
NFSv4 ACL, which is also where the `711` on the old files came from.

NixOS never changes the gid of an existing group (it logs "not applying GID
change"). If `nfs-access` already exists with another gid, delete it once
with `sudo groupdel nfs-access`, re-run `switch-to-configuration switch`, and
swap the ACL entries (`setfacl -R -x g:<old> -x d:g:<old> -m
g:nfs-access:rwX -m d:g:nfs-access:rwX /pool/media`).

## Reinstalling the system disk

The pools are untouched by a reinstall: disko only partitions the disk named
in `_disko.nix`, and `networking.hostId` stays the same, so both pools import
without `-f`. The new install needs an SSH host key that can decrypt
`secrets/oguri-cap.yaml` (the ZFS key) and `secrets/users.yaml` (umiko's
password).

1. Make a host key, outside the repo:
   ```sh
   mkdir -p ~/nixos-install/oguri-cap/etc/ssh && chmod 700 ~/nixos-install
   ssh-keygen -t ed25519 -N "" -C "" -f ~/nixos-install/oguri-cap/etc/ssh/ssh_host_ed25519_key
   nix run nixpkgs#ssh-to-age < ~/nixos-install/oguri-cap/etc/ssh/ssh_host_ed25519_key.pub
   ```
2. Put the printed `age1…` in `.sops.yaml` as `&oguri-cap`, then re-encrypt:
   ```sh
   sops updatekeys secrets/oguri-cap.yaml
   sops updatekeys secrets/users.yaml
   ```
3. Install from the NixOS minimal ISO (set a root password with `passwd`) or
   any Linux it can kexec from:
   ```sh
   nix run nixpkgs#nixos-anywhere -- \
     --flake .#oguri-cap \
     --target-host root@<ip> \
     --extra-files ~/nixos-install/oguri-cap \
     --generate-hardware-config nixos-generate-config modules/hosts/oguri-cap/_hardware-configuration.nix
   ```
   After a kexec the installer comes back on DHCP as `nixos-installer.arpa`
   with a different address, so the first run stops with "No route to host";
   rerun against that name and it skips the kexec.
4. Commit the regenerated `_hardware-configuration.nix`, then delete
   `~/nixos-install`: anyone with that key can decrypt the ZFS key.
