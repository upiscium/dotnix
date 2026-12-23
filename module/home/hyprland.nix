{ pkgs, hostname, ... }:
let
  # Toggle recording of a region, a single window or a monitor.
  # Running it again while recording stops and saves the video.
  # hyprctl is taken from the session PATH to match the running compositor.
  record = pkgs.writeShellApplication {
    name = "hypr-record";
    runtimeInputs = with pkgs; [
      coreutils
      gpu-screen-recorder
      jq
      libnotify
      slurp
    ];
    text = ''
      mode="''${1:-}"
      pidfile="''${XDG_RUNTIME_DIR:-/tmp}/hypr-record.pid"

      # Any invocation while recording stops the recording.
      if [ -f "$pidfile" ]; then
        if kill -INT "$(cat "$pidfile")" 2>/dev/null; then
          notify-send "Recording stopped."
        fi
        rm -f "$pidfile"
        exit 0
      fi
      [ "$mode" != stop ] || exit 0

      case "$mode" in
        region)
          geometry=$(slurp -f '%wx%h+%x+%y') || exit 0
          target=(-w region -region "$geometry")
          ;;
        window)
          # Offer only windows on the active workspace of each monitor.
          active=$(hyprctl monitors -j | jq -c '[.[].activeWorkspace.id]')
          boxes=$(hyprctl clients -j | jq -r --argjson ws "$active" '
            .[] | select(.mapped and (.hidden | not) and ([.workspace.id] | inside($ws)))
            | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')
          [ -n "$boxes" ] || { notify-send "No window to record."; exit 1; }
          geometry=$(printf '%s\n' "$boxes" | slurp -r -f '%wx%h+%x+%y') || exit 0
          target=(-w region -region "$geometry")
          ;;
        monitor)
          output=$(slurp -o -f '%o') || exit 0
          target=(-w "$output")
          ;;
        *)
          echo "Usage: hypr-record region|window|monitor|stop" >&2
          exit 1
          ;;
      esac

      directory="$HOME/Videos/recordings"
      mkdir -p "$directory"
      video="$directory/recording_$(date +%Y-%m-%d_%H-%M-%S).mp4"

      gpu-screen-recorder "''${target[@]}" -f 60 -a default_output -o "$video" &
      echo $! > "$pidfile"
      notify-send "Recording started." "Run the same key again to stop."
    '';
  };
in
{
  imports = [
    ../../packages/waybar/home.nix
  ];

  home.packages = with pkgs; [
    brightnessctl
    grim
    hypridle
    hyprlock
    hyprpaper
    hyprpicker
    libnotify
    nemo-with-extensions
    networkmanagerapplet
    playerctl
    record
    slurp
    swaynotificationcenter
    wofi
    wl-clipboard
    wlogout
  ];

  home.file.".config/hypr/hypridle.conf" = {
    source = ./hyprland/hypridle.conf;
  };

  home.file.".config/hypr/hyprland.lua" = {
    source = ./hyprland/hyprland.lua;
  };

  home.file.".config/hypr/keybindings.lua" = {
    source = ./hyprland/keybindings.lua;
  };

  home.file.".config/hypr/hyprlock.conf" = {
    source = ./hyprland/hyprlock.conf;
  };

  home.file.".config/hypr/hyprpaper.conf" = {
    source = ./hyprland/hyprpaper.conf;
  };

  home.file.".config/hypr/platform.lua" = {
    source = ./hyprland/platforms/${hostname}.lua;
  };

  home.file.".config/swaync" = {
    source = ./hyprland/swaync;
    recursive = true;
  };

  home.file.".config/wlogout" = {
    source = ./hyprland/wlogout;
    recursive = true;
  };

  home.file.".config/wofi" = {
    source = ./hyprland/wofi;
    recursive = true;
  };
}
