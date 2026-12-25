# Register RackPeek (the infrastructure inventory that replaced NetBox) for
# Claude Code and OpenCode, and put the IP-allocation steps where agents read.
#
# Agents hold no RackPeek key: they go through the MCP gateway (service-ui
# mcp-gateway), which tells hosts apart by source IP and adds the key itself.
# Only hosts on the gateway's allow list get the server; on the others it is
# removed, so no client keeps retrying a connection that is always refused.
{ config, lib, pkgs, hostname, ... }:
let
  # The gateway name each host must use so that it is seen under its own IP.
  gateways = {
    caspar = "https://mcp.arc.upiscium.dev"; # LAN NPM, seen as 10.12.0.3
    # Through the LAN name michael is seen as vpn-bridge (10.12.1.6, shared with
    # other clients); the tailnet NPM name keeps its own 100.64.0.1.
    michael = "https://mcp-ts.arc.upiscium.dev";
  };
  gateway = gateways.${hostname} or null;
  enabled = gateway != null;
  # /<server>/<agent>/mcp; the agent name is a self-declared label in the gateway log.
  url = agent: "${gateway}/rackpeek/${agent}/mcp";

  claudeServers = lib.optionalAttrs enabled {
    rackpeek = {
      type = "http";
      url = url "claude-code";
    };
  };
  # ritsu-netbox is the retired NetBox entry (the RITSU merge only adds).
  claudeRemove = [ "ritsu-netbox" ] ++ lib.optional (!enabled) "rackpeek";

  # OpenCode's config is a static package file shared by every host, so the
  # per-host server comes in as an extra config source (OPENCODE_CONFIG).
  opencodeConfig = pkgs.writeText "opencode-rackpeek.json" (builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    mcp.rackpeek = {
      type = "remote";
      url = url "opencode";
      enabled = true;
    };
  });
in
{
  home.sessionVariables = lib.mkIf enabled {
    OPENCODE_CONFIG = "${opencodeConfig}";
  };

  # Merge into the user-scope mcpServers of ~/.claude.json. The merge replaces the
  # whole rackpeek entry, so the old url and headersHelper go away.
  home.activation.claudeRackpeekMcp = lib.hm.dag.entryAfter [ "claudeRitsuMcp" ] ''
    run ${pkgs.bash}/bin/bash ${./claude/apply-ritsu-mcp.sh} ${pkgs.jq}/bin/jq "$HOME/.claude.json" ${lib.escapeShellArg (builtins.toJSON claudeServers)} ${lib.escapeShellArg (builtins.toJSON claudeRemove)}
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
