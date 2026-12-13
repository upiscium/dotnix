# KAGARI MVI (KUMIKI #504): the worker moves here from LXC 30003, one target at a time.
# Logins are manual after `nixos-rebuild switch` (KUMIKI components/kagari-mvi/README.md):
#   sudo -iu kagari-runner gh auth login     # GitHub (needs the `workflow` scope)
#   sudo -iu kagari-agent claude             # Claude
# Never list a target here that LXC 30003 still has in /etc/kagari-mvi/targets.
{ inputs, pkgs, ... }:

{
  imports = [ inputs.kumiki.nixosModules.kagari-mvi ];

  services.kagari-mvi = {
    enable = true;
    slots = 1;
    interval = 3;
    targets = [ "upiscium/kagari-mvi-sandbox upiscium" ];
  };

  # The agent runs `claude` from a login shell as kagari-agent, and the manual login needs
  # `sudo -iu kagari-runner gh auth login`; the module puts gh only in the units' PATH.
  environment.systemPackages = [ pkgs.claude-code pkgs.gh ];
}
