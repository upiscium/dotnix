# Register RackPeek (the infrastructure inventory that replaced NetBox) for
# Claude Code and OpenCode, and put the IP-allocation steps where agents read.
#
# The API key is never stored in Nix or the repository: it lives in
# ~/secrets/<hostname>/rackpeek-api-key (mode 600), copied from the server's
# /opt/stacks/rackpeek/rackpeek.env on dockge.
{ config, lib, pkgs, hostname, ... }:
let
  # dockge (LXC 12001), Eden SDN. Reachable from the LAN and the tailnet only.
  url = "http://10.12.2.1:8095/mcp";
  keyFile = "${config.home.homeDirectory}/secrets/${hostname}/rackpeek-api-key";

  # Claude Code runs this to get request headers; stdout must be a JSON object.
  headersHelper = pkgs.writeShellScript "rackpeek-mcp-headers" ''
    set -euo pipefail
    key="$(${pkgs.coreutils}/bin/tr -d '\r\n' < "${keyFile}")"
    ${pkgs.jq}/bin/jq -n --arg k "$key" '{"X-Api-Key": $k}'
  '';

  claudeServers = {
    rackpeek = {
      type = "http";
      inherit url;
      headersHelper = toString headersHelper;
    };
  };
in
{
  # OpenCode reads the key via {file:~/.config/rackpeek/api-key} in opencode.json.
  home.file.".config/rackpeek/api-key".source =
    config.lib.file.mkOutOfStoreSymlink keyFile;

  # Merge into the user-scope mcpServers of ~/.claude.json, and drop the retired
  # NetBox entry (the RITSU merge only adds, so it would otherwise linger).
  home.activation.claudeRackpeekMcp = lib.hm.dag.entryAfter [ "claudeRitsuMcp" ] ''
    run ${pkgs.bash}/bin/bash ${./claude/apply-ritsu-mcp.sh} ${pkgs.jq}/bin/jq "$HOME/.claude.json" ${lib.escapeShellArg (builtins.toJSON claudeServers)} '["ritsu-netbox"]'
  '';

  # The full steps, opened only when creating a guest. They stay out of the
  # always-loaded CLAUDE.md so other agents (e.g. the KAGARI runner) skip them.
  home.file.".claude/rackpeek-ip-allocation.md".source = ./rackpeek/ip-allocation-steps.md;

  # A short marked block in ~/.claude/CLAUDE.md, on every host (the multimodel block
  # is only on some hosts). OpenCode gets the same text in its AGENTS.md.
  home.activation.claudeIpAllocation = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    # The activation PATH has no awk; give the script its own.
    PATH="${pkgs.gawk}/bin:$PATH" run ${pkgs.bash}/bin/bash ${./claude/apply-md-block.sh} "$HOME/.claude/CLAUDE.md" ip-allocation ${./rackpeek/ip-allocation.md}
  '';
}
