{ lib
, callPackage
, mkTauriAppImage ? callPackage ./mkTauriAppImage.nix { }
, sources ? callPackage ../_sources/generated.nix { }
}:

let
  inherit (sources.antigravity-manager) pname version src;
in
mkTauriAppImage {
  inherit pname version src;

  binName = "antigravity-tools";
  extraBins = [ "antigravity-server" ];

  # Бинарник antigravity-tools сам форсирует GDK_BACKEND=x11 и WEBKIT_DISABLE_DMABUF_RENDERER=1
  # на Wayland/NVIDIA, а также ищет libayatana-appindicator3.so.1 по FHS-путям /usr/lib.
  # На нативном NixOS WebKitGTK 2.54.3 (и libayatana в RUNPATH) эти костыли не нужны —
  # снимаем их через --set-default, оставляя возможность ручного переопределения.
  extraWrapperArgs = [
    "--set-default"
    "ANTIGRAVITY_FORCE_WAYLAND"
    "1"
    "--set-default"
    "ANTIGRAVITY_FORCE_TRAY"
    "1"
    "--set-default"
    "WEBKIT_DISABLE_DMABUF_RENDERER"
    "0"
  ];

  meta = with lib; {
    description = "Antigravity account manager and local API relay: multi-account switching, protocol conversion, model routing";
    homepage = "https://github.com/lbjlaq/Antigravity-Manager";
    license = licenses.cc-by-nc-sa-40;
  };
}
