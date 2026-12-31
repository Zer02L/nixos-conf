{ lib
, stdenv
, autoPatchelfHook
, makeWrapper
, llvmPackages_21
, callPackage
, sources ? callPackage ../_sources/generated.nix { }
}:

let
  blood-src = sources.blood;
  clang = llvmPackages_21.clang;
  lld = llvmPackages_21.lld;
in
stdenv.mkDerivation {
  inherit (blood-src) pname version src;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];

  # Release tarball unpacks blood, blood-dev, std-store/, share/ directly at the root.
  sourceRoot = ".";

  dontStrip = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/lib/blood" "$out/bin" "$out/share/licenses/blood"
    cp -a blood blood-dev std-store share "$out/lib/blood/"
    install -Dm644 LICENSE UNICODE-LICENSE.txt THIRD-PARTY-NOTICES.md \
      -t "$out/share/licenses/blood"

    # Pin BLOOD_CC to Clang 21 to avoid the Clang 23.1.7 loop-vectorization miscompile
    # (Blood warns to use Clang 23.1.8+ or another Clang), while keeping PATH fallback
    # and wasm-ld available for WebAssembly builds.
    for bin in blood blood-dev; do
      makeWrapper "$out/lib/blood/$bin" "$out/bin/$bin" \
        --set-default BLOOD_CC "${clang}/bin/clang" \
        --suffix PATH : "${lib.makeBinPath [ clang lld ]}"
    done

    runHook postInstall
  '';

  meta = with lib; {
    description = "A fast general-purpose systems programming language with compile-time ownership and typed effects";
    homepage = "https://github.com/anomalyco/blood";
    changelog = "https://github.com/anomalyco/blood/releases/tag/v${blood-src.version}";
    license = licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "blood";
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
  };
}
