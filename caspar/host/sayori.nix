# SAYORI: the inbox (compose: inbox-api, inbox-web, ntfy) and the scheduled runner.
# Secrets are entered by hand in /etc/sayori/sayori.env (root only, the shape of
# deploy/sayori.env.example in upiscium/SAYORI). Until that file exists, nothing starts.
# The compose service uses the rootful Docker daemon (module/host/docker/rootless.nix enables both).
{ inputs, pkgs, username, ... }:

{
  imports = [ inputs.sayori.nixosModules.sayori inputs.sayori.nixosModules.report ];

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
    # "今日決めること" on top of the morning digest: up to three things that wait for the owner, from
    # the inbox, the pull requests and the session status files. One Haiku start, morning only.
    decisions.enable = true;
  };

  # The Claude Code sessions of this host that wait for an answer, shown on top of the inbox.
  # Runs only once /etc/sayori/report-token (the same key as in SAYORI_HOST_TOKENS of sayori.env)
  # and /etc/sayori/report-url exist. Both are put there by hand: when SAYORI moves to another
  # host, only the address in report-url changes, with no rebuild.
  services.sayori-report = {
    enable = true;
    user = username;
    urlFile = "/etc/sayori/report-url";
    # The session status files that wait for the owner, for "今日決めること" on the host SAYORI runs on.
    statesDir = "/home/${username}/.local/state/claude-handoff/status";
    claude = "${pkgs.claude-code}/bin/claude";
    # What MUSUBI's workers and its main session ask is in the inbox already.
    exclude = [
      "/home/${username}/.local/share/sayori-worker/data"
      "/home/${username}/musubi"
    ];
  };
}
