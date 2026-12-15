# SAYORI: the inbox (compose: inbox-api, inbox-web, ntfy) and the scheduled runner.
# Secrets are entered by hand in /etc/sayori/sayori.env (root only, the shape of
# deploy/sayori.env.example in upiscium/SAYORI). Until that file exists, nothing starts.
# The compose service uses the rootful Docker daemon (module/host/docker/rootless.nix enables both).
{ inputs, username, ... }:

{
  imports = [ inputs.sayori.nixosModules.sayori ];

  services.sayori = {
    enable = true;
    user = username;      # the runner uses this user's Claude login and connectors (from #4 on)
    openFirewall = true;  # inbox 3400 and ntfy 3401, on the LAN
  };
}
