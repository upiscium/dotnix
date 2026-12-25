{ ... }: {
  imports = [
    ./clang.nix
    ./git.nix
    # ./gpg.nix
    ../../packages/kitty/home.nix
    ../../packages/neovim/home.nix
    ../../packages/opencode/home.nix
    ../../packages/starship/home.nix
    ../../packages/tmux/home.nix
    ./mcp-gateway.nix
    ./packages.nix
    ./rackpeek.nix
    ./ssh.nix
    ./zsh.nix
  ];

  # home = rec {
  #   username = "upiscium";
  #   homeDirectory = "/home/${username}";
  #   stateVersion = "25.11";
  # };

  programs.home-manager.enable = true;
}
