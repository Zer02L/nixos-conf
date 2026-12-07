# Desktop profile — graphical environment, audio, fonts, display manager
{ config, lib, pkgs, ... }:
{
  imports = [
    ./core.nix
    ../modules/fonts.nix
    ../modules/desktop/foundation.nix
    ../modules/desktop/plasma.nix
    ../modules/desktop/noctalia-greeter.nix
    ../modules/desktop/umbriel.nix
    ../modules/desktop/we-layerd.nix
    ../modules/services/pipewire.nix
    ../modules/programs/common.nix
    ../modules/services/flatpak.nix
  ];
}
