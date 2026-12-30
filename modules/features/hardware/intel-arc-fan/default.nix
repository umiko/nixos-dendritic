# Keeps the fan of Intel Arc cards (xe driver) from staying loud after heavy use.
#
# What was observed, on an Arc Pro B60 (2026-12-30, kernels 6.18.71 and 7.3.11):
# once the load ends, the GPU temperature reading freezes near its last value
# (57 C, for minutes, with the card's memory down to 40 C) and the fan stays at
# about 2700 rpm. Keeping the GPU awake for 50 ms refreshed the reading (48 to
# 38 C) and the fan went down. Likely cause, reported by others for the same
# cards: the reading only updates while the GPU is awake, and it falls asleep
# (gt-c6) right after the load.
#
# So this wakes a sleeping card for a moment once a minute.
# Reading the usage counters of an open render node does that, without root.
{
  flake.nixosModules.intel-arc-fan = {
    key = "intel-arc-fan";

    systemd.services.intel-arc-fan = {
      description = "Refresh the temperature reading of idle Intel Arc cards";
      wantedBy = [ "multi-user.target" ];
      script = ''
        while sleep 60; do
          for node in /sys/class/drm/renderD*; do
            [ -e "$node/device/tile0/gt0/gtidle/idle_status" ] || continue
            [ "$(< "$node/device/tile0/gt0/gtidle/idle_status")" = gt-c6 ] || continue

            exec 3< "/dev/dri/''${node##*/}" || continue
            end=$((''${EPOCHREALTIME/[.,]/} + 100000))
            while [ "''${EPOCHREALTIME/[.,]/}" -lt "$end" ]; do
              while read -r _; do :; done < "/proc/$$/fdinfo/3"
            done
            exec 3<&-
          done
        done
      '';
      serviceConfig = {
        Restart = "always";
        DynamicUser = true;
        DevicePolicy = "closed";
        DeviceAllow = [ "char-drm r" ];
        PrivateNetwork = true;
        ProtectHome = true;
        ProtectProc = "invisible";
        CapabilityBoundingSet = "";
        SystemCallFilter = [ "@system-service" ];
      };
    };
  };
}
