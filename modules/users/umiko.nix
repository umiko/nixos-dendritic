# umiko, on every host that imports this.
#
# The password is a mkpasswd hash from sops (secrets/users.yaml), the same on
# every host. mutableUsers = false makes the config the only source of users
# and passwords: the hash is applied on every activation, `passwd` changes are
# reset, and users or groups created by hand are removed. root gets no
# password (sudo and SSH keys are the way in).
#
# Every host that imports this must be a recipient of secrets/users.yaml (see
# .sops.yaml). If it can't decrypt the file, umiko ends up without a password
# there, which means no sudo.
#
{ config, ... }:
let
  # Bound out here: inside the NixOS module below, `config` is the NixOS one.
  flakeConfig = config;
in
{
  flake.nixosModules.user-umiko =
    { config, lib, ... }:
    {
      imports = [ flakeConfig.flake.nixosModules.sops ];
      users.mutableUsers = false;
      sops.secrets.umiko-password = {
        sopsFile = ../../secrets/users.yaml;
        neededForUsers = true;
      };
      users.users.umiko = {
        isNormalUser = true;
        extraGroups = [ "wheel" ];
        uid = 3000;
        # All of umiko's keys (one per machine, by name, in nixos-private).
        # A host can narrow this down; gold-ship does.
        openssh.authorizedKeys.keys = lib.attrValues flakeConfig.private.sshKeys.umiko;
        # mkDefault so a host can opt out (ikuno-dictus) without this being
        # evaluated against a secret it removed.
        hashedPasswordFile = lib.mkDefault config.sops.secrets.umiko-password.path;
      };
    };
}
