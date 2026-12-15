# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ config, lib, pkgs, inputs, ... }:

{
  imports =
    [
      ./claude-remote-control.nix
      ./kagari-mvi.nix
      ./sayori.nix
      ./firewall.nix
      ./hardware.nix
      ./ipfix.nix
      ../../common/host
      ../../module/host/nas.nix
      ../../module/host/headscale.nix
      ../../module/host/proxmox.nix
      ../../module/host/docker/rootless.nix
    ]
    ++ (with inputs.nixos-hardware.nixosModules; [
      common-cpu-amd
      common-pc-ssd
    ]);

  # Bootloader.
  # boot.kernelPackages = pkgs.linuxKernel.packages.linux_zen;
  # boot.kernelPackages = pkgs.linuxPackages_latest;
  # boot.loader.systemd-boot.enable = true;
  # boot.loader.efi.canTouchEfiVariables = true;

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;
  services.xserver.displayManager.lightdm.enable = false;

  # caspar is a Proxmox VM with no sound card: alsa-store fails on every switch (no asound.state).
  hardware.alsa.enablePersistence = lib.mkForce false;

  # environment.systemPackages = with pkgs; [ ];

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "26.05"; # Did you read the comment?
}
