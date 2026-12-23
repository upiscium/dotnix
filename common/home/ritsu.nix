# Register the RITSU MCP gateway for Claude Code and OpenCode.
#
# The bearer token is never stored in Nix or the repository: both clients read
# it at runtime from ~/secrets/<hostname>/ritsu-token (one token per host).
{ config, lib, pkgs, hostname, ... }:
let
  # RITSU gateway (data plane); each published server lives under /<server>/mcp.
  gateway = "https://ritsu.arc.upiscium.dev";
  tokenFile = "${config.home.homeDirectory}/secrets/${hostname}/ritsu-token";
  servers = {
    ritsu-kasane = "/kasane/kasane";
    ritsu-kasane-writer = "/kasane-writer/kasane-writer";
    ritsu-netbox = "/netbox/mcp";
    ritsu-obsidian = "/obsidian/mcp";
  };

  # Claude Code runs this to get request headers; stdout must be a JSON object.
  headersHelper = pkgs.writeShellScript "ritsu-mcp-headers" ''
    set -euo pipefail
    token="$(${pkgs.coreutils}/bin/tr -d '\r\n' < "${tokenFile}")"
    ${pkgs.jq}/bin/jq -n --arg t "$token" '{Authorization: ("Bearer " + $t)}'
  '';

  claudeServers = lib.mapAttrs (_: path: {
    type = "http";
    url = gateway + path;
    headersHelper = toString headersHelper;
  }) servers;
in
{
  # OpenCode reads RITSU_GATEWAY via {env:RITSU_GATEWAY} in opencode.json.
  home.sessionVariables.RITSU_GATEWAY = gateway;

  # Stable, host-independent path for OpenCode (its config is a static package
  # file and cannot name the host): ~/.config/ritsu/token -> the per-host token.
  home.file.".config/ritsu/token".source =
    config.lib.file.mkOutOfStoreSymlink tokenFile;

  # Merge into the user-scope mcpServers of ~/.claude.json without touching
  # anything else Claude Code keeps in that file.
  home.activation.claudeRitsuMcp = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pkgs.bash}/bin/bash ${./claude/apply-ritsu-mcp.sh} ${pkgs.jq}/bin/jq "$HOME/.claude.json" ${lib.escapeShellArg (builtins.toJSON claudeServers)}
  '';
}
