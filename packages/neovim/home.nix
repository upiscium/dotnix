{ config, pkgs, ... }:
let
  neovim = pkgs.callPackage ./default.nix { inherit pkgs; };
in
{
  home.packages = [ neovim ];

  # Keep lazy.nvim's lockfile in this repository. It is linked out of the
  # store so `:Lazy update` / `:Lazy restore` read and write the checkout
  # directly; commit the resulting diff to pin plugin versions.
  xdg.configFile."nvim/lazy-lock.json" = {
    source = config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/dotnix/packages/neovim/lazy-lock.json";
    force = true;
  };
}
