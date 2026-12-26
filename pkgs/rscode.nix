{ lib
, stdenv
, autoPatchelfHook
, jq
, wrapGAppsHook3
, cairo
, glib
, glib-networking
, gtk3
, libx11
, libxcb
, libxkbcommon
, openssl
, sqlite
, vulkan-loader
, wayland
, webkitgtk_4_1
, curl
, sources ? callPackage ../_sources/generated.nix { }
, callPackage
}:

stdenv.mkDerivation (finalAttrs: {
  inherit (sources.rscode) pname version src;

  nativeBuildInputs = [
    autoPatchelfHook
    jq
    wrapGAppsHook3
  ];

  buildInputs = [
    cairo
    glib
    glib-networking
    gtk3
    libx11
    libxcb
    libxkbcommon
    openssl
    sqlite
    stdenv.cc.cc.lib
    webkitgtk_4_1
  ];

  runtimeDependencies = [
    vulkan-loader
    wayland
  ];

  dontStrip = true;
  dontWrapGApps = true;

  # Disable the built-in self-updater: updates come from the flake/nvfetcher.
  postPatch = ''
    jq 'del(.updateUrl)' resources/app/product.json > product.json.new
    mv product.json.new resources/app/product.json
  '';

  installPhase = ''
    runHook preInstall
    mkdir --parents $out/bin $out/lib
    cp --recursive . $out/lib/rscode
    ln --symbolic $out/lib/rscode/bin/rscode $out/bin/rscode
    install -D --mode=644 com.rokartur.rscode.desktop --target-directory=$out/share/applications
    install -D --mode=644 rscode.png --target-directory=$out/share/icons/hicolor/512x512/apps
    runHook postInstall
  '';

  postFixup = ''
    wrapGApp $out/lib/rscode/rscode --suffix PATH : ${lib.makeBinPath [ curl ]}
  '';

  meta = {
    description = "VS Code, rebuilt in Rust";
    homepage = "https://github.com/rokartur/rscode";
    license = lib.licenses.asl20;
    mainProgram = "rscode";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
