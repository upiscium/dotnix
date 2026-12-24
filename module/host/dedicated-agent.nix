# Base of the VMs that run one agent service each (kagari/, sayori/): the shared host settings,
# minus what an unattended host should not have.
{ config, lib, ... }:

let
  cfg = config.dedicatedAgent;
in
{
  imports = [
    ../../common/host
    ./proxmox.nix
  ];

  options.dedicatedAgent.placeholders = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = "Values in this configuration that are still guesses. While any is listed, the system builds but refuses to be activated.";
  };

  config = {
    nixpkgs.config.allowUnfree = true;

    # No passwordless root here (common/host allows it): an agent must not be one `sudo` away from
    # rewriting its own host. Set a password for upiscium when the VM is made, or sudo cannot be used.
    security.sudo.wheelNeedsPassword = lib.mkForce true;
    # Only the owner's key logs in (common/host also admits a training worker's key).
    users.users.upiscium.openssh.authorizedKeys.keys = lib.mkForce [ ];

    # Only the ports a host opens by name: no KDE Connect range, no mDNS.
    networking.firewall = {
      allowedTCPPortRanges = lib.mkForce [ ];
      allowedUDPPortRanges = lib.mkForce [ ];
    };
    services.avahi.openFirewall = lib.mkForce false;

    # A VM without a screen or a sound card (as caspar).
    services.xserver.displayManager.lightdm.enable = false;
    hardware.alsa.enablePersistence = lib.mkForce false;
    services.fstrim.enable = true;

    warnings = map (what: "${config.networking.hostName}: placeholder left: ${what}") cfg.placeholders;
    system.preSwitchChecks = lib.mkIf (cfg.placeholders != [ ]) {
      dedicatedAgentPlaceholders = ''
        echo "${config.networking.hostName}: refusing to activate, placeholders left:" >&2
        ${lib.concatMapStringsSep "\n" (what: "echo ${lib.escapeShellArg "  - ${what}"} >&2") cfg.placeholders}
        false
      '';
    };
  };
}
