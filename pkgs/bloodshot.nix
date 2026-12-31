{ lib
, stdenv
, autoPatchelfHook
, makeWrapper
, wayland
, libxkbcommon
, libxcb
, harfbuzz
, fontconfig
, freetype
, libGLU
, fribidi
, libexif
, cairo
, ffmpeg_8
, zlib
, libpng
, vulkan-loader
, callPackage
, sources ? callPackage ../_sources/generated.nix { }
}:

let
  bloodshot-src = sources.bloodshot;
in
stdenv.mkDerivation {
  inherit (bloodshot-src) pname version src;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = [
    wayland
    libxkbcommon
    libxcb
    harfbuzz
    fontconfig
    freetype
    libGLU
    fribidi
    libexif
    cairo
    ffmpeg_8
    zlib
    libpng
    stdenv.cc.cc.lib
  ];

  sourceRoot = ".";

  dontStrip = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 bloodshot "$out/libexec/bloodshot/bloodshot"
    install -Dm644 LICENSE THIRD-PARTY-NOTICES.md -t "$out/share/licenses/bloodshot"

    mkdir -p "$out/bin"
    makeWrapper "$out/libexec/bloodshot/bloodshot" "$out/bin/bloodshot" \
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath [ vulkan-loader ]}" \
      --prefix PATH : "${lib.makeBinPath [ ffmpeg_8 ]}" \
      --set MANGOHUD 0

    runHook postInstall
  '';

  meta = with lib; {
    description = "A code-first film studio written in Blood";
    homepage = "https://github.com/anomalyco/bloodshot";
    changelog = "https://github.com/anomalyco/bloodshot/releases/tag/v${bloodshot-src.version}";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "bloodshot";
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
  };
}
