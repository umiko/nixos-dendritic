# The group that may read and write the NFS share on oguri-cap.
#
# NFS (sec=sys) compares raw numbers, not names, so the gid has to be the
# same on the server and on every client: it is fixed here instead of being
# picked by NixOS per host. Access on the share itself comes from POSIX ACLs
# for this group (see the oguri-cap note in Obsidian), not from file ownership.
#
{
  flake.nixosModules.group-nfs-access = {
    key = "group-nfs-access";
    users.groups.nfs-access = {
      gid = 13000;
      members = [ "umiko" ];
    };
  };
}
