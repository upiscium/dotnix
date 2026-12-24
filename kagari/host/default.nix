# kagari: a Proxmox VM that only runs KAGARI MVI.
{ ... }:

{
  imports = [
    ./hardware.nix
    ./ipfix.nix
    ./kagari-mvi.nix
    ../../module/host/dedicated-agent.nix
  ];

  # Remove a line when its value is the real one.
  dedicatedAgent.placeholders = [
    "disk: host/hardware.nix has no real UUID"
    "address: host/ipfix.nix is not checked against NetBox"
  ];

  system.stateVersion = "26.05";
}
