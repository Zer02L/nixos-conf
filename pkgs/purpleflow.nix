{ lib
, stdenv
, dpkg
, autoPatchelfHook
, makeWrapper
, alsa-lib
, at-spi2-core
, cairo
, cups
, dbus
, glib
, gtk3
, libgbm
, libnotify
, libsecret
, libx11
, libxcomposite
, libxdamage
, libxext
, libxfixes
, libxkbcommon
, libxrandr
, libXScrnSaver
, libxtst
, nspr
, nss
, pango
, systemd
, util-linux
, xdg-utils
, sources ? callPackage ../_sources/generated.nix { }
, callPackage
}:

stdenv.mkDerivation (finalAttrs: {
  inherit (sources.purpleflow) pname version src;

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [
    alsa-lib
    at-spi2-core
    cairo
    cups
    dbus
    glib
    gtk3
    libgbm
    libnotify
    libsecret
    libx11
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    libXScrnSaver
    libxtst
    nspr
    nss
    pango
    systemd
    util-linux
  ];

  dontConfigure = true;
  dontBuild = true;

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src .
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    mkdir --parents $out/bin $out/lib/purpleflow
    cp --recursive opt/PurpleFlow/. $out/lib/purpleflow/

    # Updates are handled by nvfetcher + home-manager; keep electron-updater inactive.
    rm --force $out/lib/purpleflow/resources/package-type \
      $out/lib/purpleflow/resources/app-update.yml \
      $out/lib/purpleflow/resources/apparmor-profile

    # Drop prebuilt node-pty binaries for other platforms.
    rm --force --recursive \
      $out/lib/purpleflow/resources/app.asar.unpacked/node_modules/node-pty/prebuilds

    # Nix store is not SUID; unprivileged user namespaces provide the sandbox.
    chmod 0755 $out/lib/purpleflow/chrome-sandbox

    # Vanilla Electron 44 reads ELECTRON_OZONE_PLATFORM_HINT from the environment;
    # passing --ozone-platform-hint in argv breaks PurpleFlow's strict CLI parser.
    makeWrapper $out/lib/purpleflow/purpleflow $out/bin/purpleflow \
      --set-default ELECTRON_OZONE_PLATFORM_HINT auto \
      --prefix PATH : ${lib.makeBinPath [ xdg-utils ]}

    install -D --mode=644 usr/share/applications/purpleflow.desktop \
      $out/share/applications/purpleflow.desktop
    substituteInPlace $out/share/applications/purpleflow.desktop \
      --replace-fail "Exec=/opt/PurpleFlow/purpleflow" "Exec=purpleflow"
    cp --recursive usr/share/icons $out/share/

    runHook postInstall
  '';

  meta = with lib; {
    description = "Desktop orchestrator that runs Claude Code and Codex through plan, implement, verify and review stages";
    homepage = "https://github.com/PurpleSchool/purpleflow";
    license = licenses.mit;
    mainProgram = "purpleflow";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
  };
})
