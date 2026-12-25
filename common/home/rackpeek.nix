# Put the IP-allocation steps for RackPeek (the infrastructure inventory) where
# agents read. The server itself is registered in ./mcp-gateway.nix.
{ lib, pkgs, ... }:
{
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
