{ lib
, stdenv
, appimageTools
, autoPatchelfHook
, wrapGAppsHook3
, webkitgtk_4_1
, gtk3
, libsoup_3
, glib
, glib-networking
, gsettings-desktop-schemas
, cairo
, gdk-pixbuf
, dbus
, libayatana-appindicator
, libx11
, libxi
, gst_all_1
}:

# Общий билдер для Tauri/WebKitGTK AppImage-приложений.
# Вместо appimageTools.wrapType2 (который тащит зашитый Ubuntu 22.04 WebKitGTK
# с патчем отключения DMABUF на NVIDIA и хуком GDK_BACKEND=x11) извлекает
# бинарники и ресурсы из AppImage и связывает их с системными NixOS
# webkitgtk_4_1 + gtk3 через autoPatchelfHook и wrapGAppsHook3.
{ pname
, version
, src
, binName ? pname
, extraBins ? [ ]
, resourceDirs ? [ ]
, extraBuildInputs ? [ ]
, extraRuntimeDependencies ? [ ]
, extraWrapperArgs ? [ ]
, desktopCategories ? "Development;Utility;"
, extraInstallCommands ? ""
, meta ? { }
}:

let
  appimageContents = appimageTools.extract {
    inherit pname version src;
  };
in
stdenv.mkDerivation {
  inherit pname version;

  src = appimageContents;

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  nativeBuildInputs = [
    autoPatchelfHook
    wrapGAppsHook3
  ];

  buildInputs = [
    stdenv.cc.cc.lib
    webkitgtk_4_1
    gtk3
    libsoup_3
    glib
    glib-networking
    gsettings-desktop-schemas
    cairo
    gdk-pixbuf
    dbus
    libayatana-appindicator
    gst_all_1.gstreamer
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gst-plugins-bad
  ] ++ extraBuildInputs;

  runtimeDependencies = [
    libayatana-appindicator
    libx11
    libxi
  ] ++ extraRuntimeDependencies;

  installPhase = ''
    runHook preInstall

    if [ ! -x "$src/usr/bin/${binName}" ]; then
      echo "ERROR: expected executable '$src/usr/bin/${binName}' not found; available in $src/usr/bin:" >&2
      ls -la "$src/usr/bin" >&2 || true
      exit 1
    fi

    mkdir -p "$out/bin" "$out/lib" "$out/share/applications" "$out/share/pixmaps" "$out/share/icons/hicolor/512x512/apps"

    install -Dm755 "$src/usr/bin/${binName}" "$out/bin/${binName}"

    ${lib.concatMapStringsSep "\n" (extraBin: ''
      if [ ! -x "$src/usr/bin/${extraBin}" ]; then
        echo "ERROR: expected extraBin '$src/usr/bin/${extraBin}' not found" >&2
        exit 1
      fi
      install -Dm755 "$src/usr/bin/${extraBin}" "$out/bin/${extraBin}"
    '') extraBins}

    ${lib.concatMapStringsSep "\n" (resDir: ''
      if [ -d "$src/usr/lib/${resDir}" ]; then
        mkdir -p "$out/lib/${resDir}"
        cp -r --no-preserve=mode "$src/usr/lib/${resDir}/." "$out/lib/${resDir}/"
      fi
    '') resourceDirs}

    desktopSrc=$(find "$src" -maxdepth 4 -name '*.desktop' -print -quit || true)
    if [ -n "$desktopSrc" ]; then
      install -m 444 -D "$desktopSrc" "$out/share/applications/${pname}.desktop"
      sed_args=(
        -e ${lib.escapeShellArg "s|^Exec=.*|Exec=${pname} %U|"}
        -e ${lib.escapeShellArg "s|^Icon=.*|Icon=${pname}|"}
      )
      ${lib.optionalString (desktopCategories != null) ''
        sed_args+=(-e ${lib.escapeShellArg "s|^Categories=.*|Categories=${desktopCategories}|"})
      ''}
      sed -i "''${sed_args[@]}" "$out/share/applications/${pname}.desktop"
    fi

    if [ -d "$src/usr/share/icons" ]; then
      cp -r --no-preserve=mode "$src/usr/share/icons" "$out/share/"
    fi
    for icon in \
      "$src"/usr/share/icons/hicolor/512x512/apps/*.png \
      "$src"/usr/share/icons/hicolor/256x256/apps/*.png \
      "$src"/usr/share/icons/hicolor/128x128/apps/*.png \
      "$src"/*.png; do
      if [ -f "$icon" ]; then
        install -m 444 -D "$icon" "$out/share/pixmaps/${pname}.png"
        install -m 444 -D "$icon" "$out/share/icons/hicolor/512x512/apps/${pname}.png"
        break
      fi
    done

    ${extraInstallCommands}

    runHook postInstall
  '';

  preFixup = lib.optionalString (extraWrapperArgs != [ ]) ''
    gappsWrapperArgs+=(${lib.escapeShellArgs extraWrapperArgs})
  '';

  # Симлинк после wrapGAppsHook3, чтобы не оборачивать alias дважды.
  postFixup = lib.optionalString (binName != pname) ''
    ln -s ${lib.escapeShellArg binName} "$out/bin/${pname}"
  '';

  meta = {
    platforms = [ "x86_64-linux" ];
    mainProgram = pname;
  } // meta;
}
