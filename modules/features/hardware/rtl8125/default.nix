{
  # Realtek RTL8125 2.5GbE NICs (driver: r8169, PCI ID 10ec:8125).
  #
  # r8169 turns ASPM off when it binds the RTL8125, which keeps the CPU package
  # out of deeper C-states. This turns L1 back on for the NIC's PCIe link.
  #
  # What was observed: on oguri-cap (ASRock Z790 Pro RS, onboard RTL8125 rev 05)
  # L1 ran without link errors in testing on 2026-11-02, as the same rule on
  # its previous Proxmox install. Not verified on other boards.
  #
  # Matches "add" as well as "bind" because r8169 binds in the initrd, before
  # this rule exists; the coldplug replay after switch-root only sends add
  # events.
  flake.nixosModules.rtl8125 = {
    key = "rtl8125";
    services.udev.extraRules = ''
      ACTION=="add|bind", SUBSYSTEM=="pci", DRIVER=="r8169", ATTR{vendor}=="0x10ec", ATTR{device}=="0x8125", ATTR{link/l1_aspm}="1"
    '';
  };
}
