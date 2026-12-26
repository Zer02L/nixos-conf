{ lib
, buildGoModule
, pkg-config
, makeWrapper
, go
, nodejs
, gcc
, gtk4
, webkitgtk_6_0
, callPackage
, sources ? callPackage ../_sources/generated.nix { }
}:

let
  wails3-src = sources.wails3;
in
buildGoModule (finalAttrs: {
  pname = "wails3";
  inherit (wails3-src) version src;

  sourceRoot = "wails-${finalAttrs.version}/v3";

  vendorHash = "sha256-63RLPoD8i6ojAYcUApaI84EIj9ExklrkoJd4j/9KAoM=";

  subPackages = [ "cmd/wails3" ];

  # Wrapper puts the Go toolchain on PATH for building Wails apps.
  allowGoReference = true;

  # CLI tests spawn task builds that write to $HOME; the build sandbox sets
  # HOME=/homeless-shelter, so they fail even though the binary builds fine.
  doCheck = false;

  nativeBuildInputs = [
    pkg-config
    makeWrapper
  ];

  # Wails apps are built with Go, CGO, pkg-config, npm and GTK4/WebKitGTK 6.0.
  propagatedBuildInputs = [
    pkg-config
    go
    gcc
    nodejs
    gtk4
    webkitgtk_6_0
  ];

  ldflags = [
    "-s"
    "-w"
  ];

  postFixup = ''
    wrapProgram "$out/bin/wails3" \
      --prefix PATH : "${
        lib.makeBinPath [ pkg-config go gcc nodejs ]
      }" \
      --prefix PKG_CONFIG_PATH : "$PKG_CONFIG_PATH" \
      --prefix LD_LIBRARY_PATH : "${
        lib.makeLibraryPath (lib.closePropagation [ gtk4 webkitgtk_6_0 ])
      }"
  '';

  meta = with lib; {
    description = "Wails v3 CLI - build desktop applications using Go & Web Technologies";
    homepage = "https://wails.io";
    license = licenses.mit;
    platforms = platforms.linux;
    mainProgram = "wails3";
  };
})
