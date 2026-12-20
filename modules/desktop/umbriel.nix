{ inputs, pkgs, ... }:
{
  programs.umbriel = {
    enable = true;
    package = inputs.umbriel.packages.${pkgs.stdenv.hostPlatform.system}.default;
    portalPackage = inputs.umbriel.packages.${pkgs.stdenv.hostPlatform.system}.xdg-desktop-portal-umbriel;
  };

  # Штатный fallback для интерфейсов, которые Umbriel не реализует,
  # и для FileChooser, если Luciole недоступен (см. umbriel-portals.conf).
  xdg.portal.extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
}
