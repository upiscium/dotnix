# KAGARI MVI on its own host. It starts idle: `targets` is empty, so the timer finds nothing to do.
# Never list a target here that caspar/host/kagari-mvi.nix still lists: two hosts on one target fight
# over its labels. Move the rows in one commit, and rebuild caspar first.
# Logins are manual after the first `nixos-rebuild switch` (KUMIKI components/kagari-mvi/README.md):
#   sudo -iu kagari-runner gh auth login     # GitHub (needs the `workflow` scope)
#   sudo -iu kagari-agent claude             # Claude
{ config, inputs, lib, pkgs, ... }:

let
  address = (lib.head config.networking.interfaces.ens18.ipv4.addresses).address;
in
{
  imports = [ inputs.kumiki.nixosModules.kagari-mvi ];

  # slots, interval and Pi as on caspar.
  services.kagari-mvi = {
    enable = true;
    slots = 3;
    interval = 3;
    apiBind = "${address}:30003";
    piPackage = pkgs.pi-coding-agent;
    targets = [ ];
  };

  # The agent runs `claude` from a login shell as kagari-agent.
  environment.systemPackages = [ pkgs.claude-code ];

  networking.firewall.allowedTCPPorts = [ 30003 ];
}
