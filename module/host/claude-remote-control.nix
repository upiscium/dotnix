{ config, pkgs, lib, ... }:

# Claude Code Remote Control: one `claude remote-control` server per directory,
# kept alive by a loop inside a dedicated tmux socket, so that a new session can
# be started in that directory from claude.ai/code at any time.
# Runs as upiscium with the personal Claude account (the default ~/.claude).
# Hosts list their directories in `claudeRemoteControl.{repos,dirs}`.
#
# Sessions are disposable. A session does not survive a restart of this
# service or of the host, and nothing tries to bring it back: Claude Code
# allows one `claude remote-control` per directory, so reattaching a session in
# the server's own directory always fails (2026-12-23). Context is kept outside
# the session instead (module/home/claude-handoff.nix): start a new session and
# ask it to continue.
#
# Before the server starts, the directory is marked as trusted in
# ~/.claude.json, so that the trust prompt cannot stop it. The home directory's
# trust is never saved by Claude Code; do not list it.
let
  user = "upiscium";
  home = "/home/${user}";
  cfg = config.claudeRemoteControl;

  claude = pkgs.claude-code;

  # Tools the spawned sessions rely on, pinned so the service does not depend
  # on the Home Manager profile alone.
  toolPath = lib.makeBinPath (with pkgs; [ git gh ripgrep fd jq coreutils ]);

  loop = pkgs.writeShellScript "claude-rc-loop" ''
    export PATH=${toolPath}:${home}/.nix-profile/bin:/etc/profiles/per-user/${user}/bin:/run/current-system/sw/bin
    # Lets sessions reach the user's systemd manager (claude-job).
    export XDG_RUNTIME_DIR=/run/user/$(id -u)
    export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
    unset CLAUDE_CONFIG_DIR
    unset ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN ANTHROPIC_BASE_URL \
          CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC DISABLE_GROWTHBOOK
    # No pre-created session: in worktree mode it would run in the main checkout
    # instead of an isolated worktree.
    while true; do
      ${claude}/bin/claude remote-control --spawn "$2" --no-create-session-in-dir --name "$1"
      sleep 15
    done
  '';

  # $1 = directory. Marks it trusted in ~/.claude.json if it is not yet.
  # Serialised between the services of this module by flock; a running Claude
  # process may still rewrite the file, in which case the next start retries.
  trust = pkgs.writeShellScript "claude-rc-trust" ''
    set -eu
    export PATH=${lib.makeBinPath (with pkgs; [ jq coreutils util-linux ])}
    conf=${home}/.claude.json
    [ -f "$conf" ] || exit 0
    exec 9>${home}/.claude.json.dotnix-lock
    flock 9
    if jq -e --arg d "$1" '.projects[$d].hasTrustDialogAccepted == true' "$conf" >/dev/null; then
      exit 0
    fi
    tmp=$(mktemp "$conf.dotnix.XXXXXX")
    jq --arg d "$1" '.projects[$d] = ((.projects[$d] // {}) + {hasTrustDialogAccepted: true})' \
      "$conf" > "$tmp"
    chmod --reference="$conf" "$tmp"
    mv -f "$tmp" "$conf"
  '';

  # $1 = service name, $2 = spawn mode.
  start = pkgs.writeShellScript "claude-rc-start" ''
    set -u
    # The reattach list of the previous design; no longer used.
    rm -f ${home}/.local/state/claude-rc/$1.tsv
    ${pkgs.tmux}/bin/tmux -L rc-$1 new-session -d -s rc -n server ${loop} "$1" "$2"
  '';

  mkSvc = spawn: name: dir: lib.nameValuePair "claude-rc-${lib.toLower name}" {
    description = "Claude Code Remote Control (${name})";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    # Restarting this unit ends every session it started. A rebuild therefore
    # does not restart it; the new definition applies at the next reboot or at
    # `sudo systemctl restart claude-rc-<name>`.
    restartIfChanged = false;
    serviceConfig = {
      Type = "forking";
      User = user;
      WorkingDirectory = dir;
      ExecStartPre = "${trust} ${dir}";
      ExecStart = "${start} ${name} ${spawn}";
      ExecStop = "${pkgs.tmux}/bin/tmux -L rc-${name} kill-server";
      # Bring the server back if tmux itself dies.
      Restart = "always";
      RestartSec = 30;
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

  config = {
    systemd.services =
      lib.mapAttrs' (mkSvc "worktree") cfg.repos // lib.mapAttrs' (mkSvc "same-dir") cfg.dirs;
    # claude-job runs long work in the user's manager, outside these services.
    users.users.${user}.linger = true;
  };
}
