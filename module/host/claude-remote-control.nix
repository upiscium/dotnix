{ config, pkgs, lib, ... }:

# Claude Code Remote Control: one `claude remote-control --spawn worktree`
# server per repository (`--spawn same-dir` for plain directories), kept alive
# by a loop inside a dedicated tmux socket.
# Runs as upiscium with the personal Claude account (the default ~/.claude).
# Each repository must have been started once by hand so that the Remote
# Control, trust and spawn-mode prompts are already answered. The home
# directory's trust is never saved, so its prompt reappears on every start.
# Hosts list their directories in `claudeRemoteControl.{repos,dirs}`.
#
# Sessions survive a restart of the service (reboot, rebuild): every minute,
# and once more right before the service stops, the bridge session ID and
# working directory of each live session in this service's cgroup are written
# to ~/.local/state/claude-rc/<name>.tsv. On start, each listed session is
# reattached with `claude remote-control --session-id`, which brings back both
# the claude.ai session and its conversation. A turn that was running when the
# service stopped is lost, and a session whose directory is gone is skipped.
# Sessions only write ~/.claude/sessions/<pid>.json while they run (it is
# removed on a clean exit), so the list has to be taken before they stop.
let
  user = "upiscium";
  home = "/home/${user}";
  cfg = config.claudeRemoteControl;

  claude = pkgs.claude-code;

  # Tools the spawned sessions rely on, pinned so the service does not depend
  # on the Home Manager profile alone.
  toolPath = lib.makeBinPath (with pkgs; [ git gh ripgrep fd jq coreutils ]);

  stateDir = "${home}/.local/state/claude-rc";

  # Common environment for the server and for reattached sessions.
  envSetup = ''
    export PATH=${toolPath}:${home}/.nix-profile/bin:/etc/profiles/per-user/${user}/bin:/run/current-system/sw/bin
    unset CLAUDE_CONFIG_DIR
    unset ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL \
          CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC DISABLE_GROWTHBOOK
  '';

  loop = pkgs.writeShellScript "claude-rc-loop" ''
    ${envSetup}
    # No pre-created session: in worktree mode it would run in the main checkout
    # instead of an isolated worktree.
    while true; do
      ${claude}/bin/claude remote-control --spawn "$2" --no-create-session-in-dir --name "$1"
      sleep 15
    done
  '';

  # $1 = bridge session ID. Runs in the session's own directory; exits when the
  # session ends or can no longer be reattached.
  reattach = pkgs.writeShellScript "claude-rc-reattach" ''
    ${envSetup}
    exec ${claude}/bin/claude remote-control --session-id "$1"
  '';

  # $1 = service name. Writes "<bridge session ID>\t<cwd>" for every live
  # session in this service's cgroup.
  snapshot = pkgs.writeShellScript "claude-rc-snapshot" ''
    set -u
    export PATH=${lib.makeBinPath (with pkgs; [ jq coreutils gnugrep ])}
    unit="claude-rc-$(echo "$1" | tr '[:upper:]' '[:lower:]').service"
    out=${stateDir}/$1.tsv
    mkdir -p ${stateDir}
    tmp=$(mktemp "$out.XXXXXX")
    for f in ${home}/.claude/sessions/*.json; do
      [ -e "$f" ] || continue
      pid=$(jq -r '.pid // empty' "$f" 2>/dev/null) || continue
      [ -n "$pid" ] || continue
      grep -qs "/$unit\$" "/proc/$pid/cgroup" || continue
      jq -r 'select(.bridgeSessionId != null and .cwd != null)
             | [.bridgeSessionId, .cwd] | @tsv' "$f" 2>/dev/null || true
    done | sort -u > "$tmp"
    mv "$tmp" "$out"
  '';

  # $1 = service name, $2 = spawn mode.
  start = pkgs.writeShellScript "claude-rc-start" ''
    set -u
    tmux="${pkgs.tmux}/bin/tmux -L rc-$1"
    $tmux new-session -d -s rc -n server ${loop} "$1" "$2"
    if [ -s ${stateDir}/$1.tsv ]; then
      while IFS=$'\t' read -r id dir; do
        [ -n "$id" ] && [ -d "$dir" ] || continue
        $tmux new-window -d -t rc -c "$dir" ${reattach} "$id"
      done < ${stateDir}/$1.tsv
    fi
    # Give reattached sessions time to register before the first snapshot, so
    # a quick second restart does not forget them.
    $tmux new-window -d -t rc -n snapshot \
      "sleep 120; while true; do ${snapshot} $1; sleep 60; done"
  '';

  stop = pkgs.writeShellScript "claude-rc-stop" ''
    tmux="${pkgs.tmux}/bin/tmux -L rc-$1"
    # Stop the periodic snapshot first so it cannot record half-stopped
    # sessions, then take the final one while every session is still alive.
    $tmux kill-window -t rc:snapshot 2>/dev/null
    ${snapshot} "$1"
    $tmux kill-server
  '';

  mkSvc = spawn: name: dir: lib.nameValuePair "claude-rc-${lib.toLower name}" {
    description = "Claude Code Remote Control (${name})";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    serviceConfig = {
      Type = "forking";
      User = user;
      WorkingDirectory = dir;
      ExecStart = "${start} ${name} ${spawn}";
      ExecStop = "${stop} ${name}";
      # upiscium has passwordless sudo; keep remote sessions from using it.
      NoNewPrivileges = true;
    };
  };
in
{
  options.claudeRemoteControl = {
    # Service name suffix -> repository checkout (must be a primary clone, not a
    # git worktree: `.git` has to be a directory).
    repos = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
    };
    # Service name suffix -> plain directory (not a git repository). Worktrees
    # are unavailable here, so sessions share the directory itself.
    dirs = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
    };
  };

  config.systemd.services =
    lib.mapAttrs' (mkSvc "worktree") cfg.repos // lib.mapAttrs' (mkSvc "same-dir") cfg.dirs;
}
