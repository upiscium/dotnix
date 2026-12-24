# SAYORI on its own host. Nothing starts until /etc/sayori/sayori.env exists (root only, the shape of
# deploy/sayori.env.example in upiscium/SAYORI). Do not put it here while caspar still runs SAYORI:
# both would send the digests and the notifications.
#
# Unlike caspar, the runner has its own user, without sudo and without Docker. By hand, once:
#   sudo -iu sayori claude          # Claude, then check that the Gmail connector answers
#   sudo -iu sayori gh auth login   # GitHub
#   the notes at selfDir, and ~sayori/.config/sayori/{triage,slack}.md from caspar
{ inputs, pkgs, ... }:

let
  user = "sayori";
in
{
  imports = [ inputs.sayori.nixosModules.sayori ];

  users.users.${user} = {
    isNormalUser = true;
    description = "SAYORI runner";
  };

  services.sayori = {
    enable = true;
    inherit user;
    openFirewall = true; # inbox 3400 and ntfy 3401
    runnerPath = [ pkgs.claude-code pkgs.gh ];
    selfDir = "/home/${user}/self";
  };

  # For the logins above.
  environment.systemPackages = [ pkgs.claude-code pkgs.gh ];
}
