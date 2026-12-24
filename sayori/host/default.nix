# sayori: a Proxmox VM that only runs SAYORI.
{ ... }:

{
  imports = [
    ./hardware.nix
    ./ipfix.nix
    ./sayori.nix
    ../../module/host/dedicated-agent.nix
    ../../module/host/docker/rootful.nix
    ../../module/host/headscale.nix # the inbox and ntfy are opened from the Tailnet too
  ];

  # Remove a line when its value is the real one.
  dedicatedAgent.placeholders = [
    "disk: host/hardware.nix has no real UUID"
    "address: host/ipfix.nix is not checked against NetBox"
  ];

  system.stateVersion = "26.05";
}
