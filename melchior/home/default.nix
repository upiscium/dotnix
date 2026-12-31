{ ... }: {
  imports = [
    ../../common/home
    ../../module/home/claude-handoff.nix
    ./packages.nix
  ];
}
