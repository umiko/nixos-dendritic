{
  # intel-i226.nix
  #
  # Stability workarounds for Intel I225/I226 2.5GbE NICs (driver: igc).
  #
  # What was observed: on gold-ship (ASUS ProArt X870E-CREATOR WIFI, onboard
  # I226-V, PCI ID 8086:125c) the NIC dropped off the bus mid-session with
  #
  #   igc 0000:0e:00.0 enp14s0: PCIe link lost, device now detached
  #
  # on 2026-09-18, 2026-10-03 and 2026-10-19. NetworkManager could not
  # reactivate the connection afterwards and only a reboot brought it back.
  #
  # What is NOT verified: why it happens. PCIe ASPM L1 and Energy-Efficient
  # Ethernet are the commonly reported culprits for this chip, so both are turned
  # off below, but at the time of writing it is unknown whether either of them
  # actually fixes it on this hardware. Since the drops came roughly every two
  # weeks, it takes a few weeks without the error to tell.
  flake.nixosModules.intel-i226 = {
    # Turn off ASPM L1 on the NIC's PCIe link. Matching on "bind" as well as
    # "add" covers both the driver binding at boot and the coldplug trigger.
    services.udev.extraRules = ''
      ACTION=="add|bind", SUBSYSTEM=="pci", DRIVER=="igc", ATTR{link/l1_aspm}="0"
    '';

    # Turn off EEE. udev applies .link files whether or not systemd-networkd is
    # in use. Only the first matching .link file applies to a device, so this
    # one replaces systemd's 99-default.link for the NIC; the [Link] values are
    # copied from that file to keep interface naming (enp14s0) and MAC handling
    # unchanged.
    systemd.network.links."10-igc-no-eee" = {
      matchConfig.Driver = "igc";
      linkConfig = {
        NamePolicy = "keep kernel database onboard slot path";
        AlternativeNamesPolicy = "database onboard slot path mac";
        MACAddressPolicy = "persistent";
      };
      extraConfig = ''
        [EnergyEfficientEthernet]
        Enable=no
      '';
    };
  };
}
