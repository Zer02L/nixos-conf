{ lib
, stdenv
, fetchurl
, dpkg
, autoPatchelfHook
, wrapGAppsHook3
, gtk3
, webkitgtk_4_1
, libsoup_3
, glib
, makeWrapper
, callPackage
, sources ? callPackage ../_sources/generated.nix { }
}:

let
  src-info = sources.kiri;
  ui-info = sources."kiri-ui";
in
stdenv.mkDerivation rec {
  inherit (src-info) pname version;

  srcs = [ src-info.src ui-info.src ];

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    wrapGAppsHook3
    makeWrapper
  ];

  buildInputs = [
    gtk3
    webkitgtk_4_1
    libsoup_3
    glib
  ];

  dontConfigure = true;
  dontBuild = true;

  unpackPhase = ''
    runHook preUnpack
    mkdir core ui
    dpkg-deb -x ${src-info.src} core
    dpkg-deb -x ${ui-info.src} ui
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin $out/lib/kiri $out/libexec/kiri $out/share

    # Core package: daemon, CLI, Forge and bundled docker tools
    install -Dm755 core/usr/bin/kiri-init $out/bin/kiri-init
    install -Dm755 core/usr/bin/kiri-forge $out/bin/kiri-forge
    ln -s $out/bin/kiri-forge $out/bin/kfg

    # Install raw kiri cli into libexec and wrap it in bin/kiri
    install -Dm755 core/usr/bin/kiri $out/libexec/kiri/kiri-raw
    makeWrapper $out/libexec/kiri/kiri-raw $out/bin/kiri \
      --run 'if [ "$1" = "ui" ]; then shift; exec "'"$out/lib/kiri/kiri-window"'" ui "$@"; fi'

    # Copy bundled docker CLI tools and plugins
    cp -r core/usr/libexec/kiri/* $out/libexec/kiri/

    # Patch /usr/libexec/kiri/bin/docker in docker-wrapper script
    substituteInPlace $out/libexec/kiri/docker \
      --replace-fail "/usr/libexec/kiri/bin/docker" "$out/libexec/kiri/bin/docker"

    # Copy docs, polkit and NetworkManager config from core package
    cp -r core/usr/share/* $out/share/
    mkdir -p $out/share/NetworkManager/conf.d
    cp core/usr/lib/NetworkManager/conf.d/kiri.conf $out/share/NetworkManager/conf.d/

    # UI package: desktop window, icons, desktop entry and metainfo
    install -Dm755 ui/usr/lib/kiri/kiri-window $out/lib/kiri/kiri-window
    ln -s $out/lib/kiri/kiri-window $out/bin/kiri-window
    cp -r ui/usr/share/* $out/share/

    # Fix desktop file paths
    substituteInPlace $out/share/applications/kiri.desktop \
      --replace-fail "/usr/lib/kiri/kiri-window" "$out/lib/kiri/kiri-window"
    substituteInPlace $out/share/applications/kiri.desktop \
      --replace-fail "/usr/share/icons" "$out/share/icons"

    runHook postInstall
  '';

  meta = with lib; {
    description = "A small, fast container runtime for macOS, Windows and Linux";
    homepage = "https://github.com/libracoder/kiri";
    license = licenses.asl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "kiri";
  };
}
