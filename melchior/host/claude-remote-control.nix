# {
#   imports = [ ../../module/host/claude-remote-control.nix ];

#   claudeRemoteControl.dirs.Home = "/home/upiscium/Documents/Programs/";
# }
let
  home = "/home/upiscium";
  programs = "${home}/Documents/Programs";
in
{
  imports = [ ../../module/host/claude-remote-control.nix ];

  claudeRemoteControl = {
    dirs = {
      Programs = programs;
    };
  };
}
