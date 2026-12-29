{ pkgs, ... }: {
  # User-level C/C++ development policy. This is intentionally separate from
  # the Neovim package because clang-tidy also applies outside the editor.
  home.file.".clang-tidy".source = ./clang/.clang-tidy;

  # User-level clangd config. It only removes GCC-only flags that clangd
  # rejects, so it does not depend on a particular compiler path.
  home.file.".config/clangd/config.yaml".source = ./clang/config.yaml;

  home.packages = with pkgs; [
    clang-tools
  ];
}
