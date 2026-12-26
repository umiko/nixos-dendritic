# The common systemd sandbox for homelab services. Turned on per unit:
#
#   systemd.services.<name> = {
#     sandbox = true;
#     serviceConfig.NoExecPaths = [ "/var/lib/<name>" ];  # added to the list below
#     serviceConfig.UMask = lib.mkForce "0027";           # replaces a setting
#   };
#
# Lists add up with the unit's own; a setting that differs from the service's
# nixpkgs module fails the build until one side is forced. Check the result
# with `systemd-analyze security <name>`.
{
  flake.nixosModules.sandbox =
    { lib, ... }:
    {
      key = "sandbox";

      options.systemd.services = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule (
            { config, ... }:
            {
              options.sandbox = lib.mkEnableOption "the common homelab sandbox";

              config.serviceConfig = lib.mkIf config.sandbox {
                # Read-only everywhere except the paths the service is given
                ProtectSystem = "strict";
                ProtectHome = true;
                # Only pseudo devices in /dev; real ones are bound in per service
                PrivateDevices = true;

                # Nothing outside the store may be executed. noexec on "/"
                # doesn't reach other mounts (ZFS datasets, bind mounts, the
                # service's state, cache and runtime folders), so each service
                # lists its writable paths too.
                NoExecPaths = [
                  "/"
                  "/tmp"
                  "/var/tmp"
                ];
                ExecPaths = [ "/nix/store" ];

                ProtectProc = "invisible";
                ProcSubset = "pid";
                # No switching off ASLR or making readable memory executable
                LockPersonality = true;
                SystemCallArchitectures = "native";
                SystemCallFilter = [
                  "@system-service"
                  "~@privileged"
                ];
                SystemCallErrorNumber = "EPERM";
                PrivateIPC = true;
                RemoveIPC = true;
                # Not here: MemoryDenyWriteExecute, which breaks every JIT
                # (Node, .NET, OpenVINO); add it per service where it works.
              };
            }
          )
        );
      };
    };
}
