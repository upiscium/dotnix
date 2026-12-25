# SAYORI: the inbox (compose: inbox-api, inbox-web, ntfy) and the scheduled runner.
# Secrets are entered by hand in /etc/sayori/sayori.env (root only, the shape of
# deploy/sayori.env.example in upiscium/SAYORI). Until that file exists, nothing starts.
# The compose service uses the rootful Docker daemon (module/host/docker/rootless.nix enables both).
{ inputs, pkgs, username, ... }:

{
  imports = [ inputs.sayori.nixosModules.sayori ];

  services.sayori = {
    enable = true;
    user = username;      # the runner uses this user's Claude login and connectors (from #4 on)
    openFirewall = true;  # inbox 3400 and ntfy 3401, on the LAN
    # The digest reads GitHub with `gh` and Gmail through the Claude CLI (Haiku, read-only tools),
    # both with this user's own logins.
    runnerPath = [ pkgs.claude-code pkgs.gh ];
    # Reply drafts follow the owner's own notes on voice and limits (a local clone, read as files).
    selfDir = "/home/${username}/Documents/Programs/self";
    # The morning digest waits up to 13 min for 澪 (Muse). 澪 has been unreachable from about 7:50 on
    # recent mornings, so run before that (the default is 08:30).
    times.morning = "07:15";
  };
}
