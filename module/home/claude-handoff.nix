{ lib, pkgs, ... }:

# Session handoff for Claude Code (personal profile, ~/.claude only).
# Sessions are disposable: context lives outside them, under
# ~/.local/state/claude-handoff/ (status files written by /checkpoint, session
# records written by hooks, claude-job records). See
# common/home/claude/handoff/README.md.
let
  src = ../../common/home/claude/handoff;
  deps = lib.makeBinPath (with pkgs; [
    bash coreutils findutils gawk gnugrep gnused git jq inetutils systemd util-linux
  ]);

  # Store path contains "-claude-handoff-hooks/": apply.sh uses it to find and
  # replace its own entries in settings.json.
  hooks = pkgs.runCommand "claude-handoff-hooks" { } ''
    mkdir -p $out
    for h in start record; do
      cat > $out/handoff-$h <<EOF
    #!${pkgs.bash}/bin/bash
    export PATH=${deps}
    export CLAUDE_HANDOFF_CLAUDE=${pkgs.claude-code}/bin/claude
    exec ${pkgs.bash}/bin/bash ${src}/hooks/handoff-$h.sh "\$@"
    EOF
      chmod 0555 $out/handoff-$h
    done
  '';

  claudeJob = pkgs.writeShellScriptBin "claude-job" ''
    export PATH=${deps}:$PATH
    exec ${pkgs.bash}/bin/bash ${src}/bin/claude-job "$@"
  '';
in
{
  home.packages = [ claudeJob ];

  home.activation.claudeHandoff = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    # The activation PATH has no awk (and may lack sed, cmp); give apply.sh its own.
    PATH="${lib.makeBinPath (with pkgs; [ gawk gnused coreutils diffutils ])}:$PATH" \
      run ${pkgs.bash}/bin/bash ${src}/apply.sh ${pkgs.jq}/bin/jq "$HOME/.claude" ${src} ${hooks}
  '';
}
