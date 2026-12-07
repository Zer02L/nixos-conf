{ lib, ... }:
{
  services.displayManager.sddm.enable = lib.mkDefault true;
  services.desktopManager.plasma6.enable = true;
}
