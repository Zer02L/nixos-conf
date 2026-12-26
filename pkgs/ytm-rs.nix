{ lib
, stdenv
, autoPatchelfHook
, wrapGAppsHook3
, callPackage
, alsa-lib
, cairo
, dbus
, fontconfig
, gdk-pixbuf
, glib
, glib-networking
, gsettings-desktop-schemas
, gst_all_1
, gtk3
, libGL
, libsoup_3
, libx11
, libxkbcommon
, libxcursor
, libxi
, libxrandr
, openssl
, pulseaudio
, sqlite
, vulkan-loader
, wayland
, webkitgtk_4_1
, sources ? callPackage ../_sources/generated.nix { }
,
}:

stdenv.mkDerivation {
  inherit (sources.ytm-rs) pname version src;

  nativeBuildInputs = [
    autoPatchelfHook
    wrapGAppsHook3
  ];

  buildInputs = [
    alsa-lib
    cairo
    dbus
    fontconfig
    gdk-pixbuf
    glib
    glib-networking
    gsettings-desktop-schemas
    # WebKitGTK plays sound through GStreamer for the sign-in webview.
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gtk3
    libGL
    libsoup_3
    libx11
    libxkbcommon
    libxcursor
    libxi
    libxrandr
    openssl
    sqlite
    vulkan-loader
    wayland
    webkitgtk_4_1
  ];

  sourceRoot = "aeri-${sources.ytm-rs.version}-linux-x86_64";

  installPhase = ''
    runHook preInstall
    install -m 755 -D ytm-rs $out/bin/ytm-rs
    install -Dm644 ytm-rs.desktop $out/share/applications/ytm-rs.desktop
    install -Dm644 ytm-rs.png $out/share/icons/hicolor/256x256/apps/ytm-rs.png
    install -Dm644 LICENSE $out/share/licenses/ytm-rs/LICENSE
    install -Dm644 LICENSE-openssl.txt $out/share/licenses/ytm-rs/LICENSE-openssl.txt
    runHook postInstall
  '';

  preFixup = ''
    gappsWrapperArgs+=(
      --prefix LD_LIBRARY_PATH : "${
        lib.makeLibraryPath [
          libGL
          libx11
          libxkbcommon
          libxcursor
          libxi
          libxrandr
          vulkan-loader
          wayland
        ]
      }"
      # Recognize song records with parec.
      --suffix PATH : "${lib.makeBinPath [ pulseaudio ]}"
    )
  '';

  meta = with lib; {
    description = "Aeri, a native YouTube Music client";
    homepage = "https://github.com/grapedjuice/ytm-rs";
    changelog = "https://github.com/grapedjuice/ytm-rs/releases/tag/v${version}";
    license = licenses.gpl3Only;
    platforms = [ "x86_64-linux" ];
    mainProgram = "ytm-rs";
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
  };
}
