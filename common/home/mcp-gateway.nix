# Register the home MCP servers for Claude Code and OpenCode, all through one
# gateway (private service-ui repo, mcp-gateway).
#
# No token or key here: the gateway tells hosts apart by source IP and adds what
# an upstream needs. Only hosts on its allow list get the servers; on the others
# they are removed, so no client keeps retrying a connection that is refused.
{ lib, pkgs, hostname, ... }:
let
  # The gateway name each host must use so that it is seen under its own IP.
  gateways = {
    caspar = "https://mcp.arc.upiscium.dev"; # through the LAN proxy
    # Through the LAN name michael is seen as the VPN relay, which other clients
    # share; the tailnet proxy sees michael's own address.
    michael = "https://ritsu.net.upiscium.dev";
  };
  gateway = gateways.${hostname} or null;
  enabled = gateway != null;

  names = [ "obsidian" "rackpeek" ];
  # /<server>/<agent>/mcp; the agent name is a self-declared label in the log.
  servers = agent: extra: lib.genAttrs names (name: {
    url = "${gateway}/${name}/${agent}/mcp";
  } // extra);

  claudeServers = lib.optionalAttrs enabled (servers "claude-code" { type = "http"; });
  # Entries of the retired RITSU gateway, of the first trial of this one, and of
  # KASANE, which was stopped indefinitely (its route left the gateway).
  claudeRemove = [ "ritsu-kasane" "ritsu-kasane-writer" "ritsu-obsidian" "ritsu-netbox" "gw-kasane"
    "kasane" "kasane-writer" ]
    ++ lib.optionals (!enabled) names;

  # OpenCode's config is a static package file shared by every host, so the
  # per-host servers come in as an extra config source (OPENCODE_CONFIG).
  opencodeConfig = pkgs.writeText "opencode-mcp.json" (builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    mcp = servers "opencode" { type = "remote"; enabled = true; };
  });
in
{
  home.sessionVariables = lib.mkIf enabled {
    OPENCODE_CONFIG = "${opencodeConfig}";
  };

  # Merge into the user-scope mcpServers of ~/.claude.json without touching
  # anything else Claude Code keeps in that file. Each entry is replaced whole,
  # so an old url or headersHelper goes away.
  home.activation.claudeMcpServers = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pkgs.bash}/bin/bash ${./claude/apply-mcp-servers.sh} ${pkgs.jq}/bin/jq "$HOME/.claude.json" ${lib.escapeShellArg (builtins.toJSON claudeServers)} ${lib.escapeShellArg (builtins.toJSON claudeRemove)}
  '';
}
