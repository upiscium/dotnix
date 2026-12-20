# KAGARI MVI (KUMIKI #504): the worker for every target (moved from LXC 30003 on 2026-12-13).
# Logins are manual after `nixos-rebuild switch` (KUMIKI components/kagari-mvi/README.md):
#   sudo -iu kagari-runner gh auth login     # GitHub (needs the `workflow` scope)
#   sudo -iu kagari-agent claude             # Claude
# Never list a target here that LXC 30003 still has in /etc/kagari-mvi/targets.
{ inputs, pkgs, ... }:

{
  imports = [ inputs.kumiki.nixosModules.kagari-mvi ];

  services.kagari-mvi = {
    enable = true;
    slots = 3;
    interval = 3;
    apiBind = "10.12.0.3:30003";  # read-only API on the LAN, as on LXC 30003
    piPackage = pkgs.pi-coding-agent;  # KUMIKI #433: only Issues with `### 実行役：pi` use it
    targets = [
      "upiscium/KUMIKI upiscium plan=628"
      "upiscium/MUSUBI upiscium"
      "upiscium/kagari-mvi-sandbox upiscium"
      "upiscium/SAYORI upiscium"
      "upiscium/Terreate upiscium"
    ];
  };

  # The agent runs `claude` from a login shell as kagari-agent (the module puts `gh` in the
  # system itself since KUMIKI #657, for `sudo -iu kagari-runner gh auth login`).
  environment.systemPackages = [ pkgs.claude-code ];

  networking.firewall.allowedTCPPorts = [ 30003 ];
}
