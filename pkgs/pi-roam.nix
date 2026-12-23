{ lib
, stdenv
, fetchurl
, autoPatchelfHook
}:

let
  build = "202612211633";
  version = "1.10.0";
  nodeVersion = "v26.15.1";
  esbuildVersion = "0.28.2";
  piEnvVersion = "1.10.0-build.${build}";

  dlBase = "https://dl.earendil.com/pi-roam/stable/files";

  piRoamSrc = fetchurl {
    url = "${dlBase}/pi-roam-${build}.tar.gz";
    hash = "sha256-LN8s9G65ZpTsUUGflTSto0lDjqZJ7edu4JGp5X3THCI=";
  };

  nodeSrc = fetchurl {
    url = "${dlBase}/node-${nodeVersion}-esbuild-${esbuildVersion}-linux-x64-atomic-5d56a4356945d72d0279f4c3.tar.gz";
    hash = "sha256-XVakNWlF1y0CefTDY5EDo5PdfRl1C92wAzI54ppUyL8=";
  };

  piEnvSrc = fetchurl {
    url = "${dlBase}/pi-env-${piEnvVersion}-linux-x64.tar.gz";
    hash = "sha256-4rAAGpxpMm/cYtz7v0G9gUeSgJEYUmO+HXSV2UV5G1s=";
  };
in
stdenv.mkDerivation {
  pname = "pi-roam";
  version = "${version}-build.${build}";

  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  nativeBuildInputs = [
    autoPatchelfHook
  ];

  buildInputs = [
    stdenv.cc.cc.lib
  ];

  installPhase = ''
    runHook preInstall

    appDir="$out/libexec/pi-roam"
    mkdir -p "$appDir/node" "$appDir/pi-env" "$out/bin"

    tar -xzf "${piRoamSrc}" -C "$appDir"
    tar -xzf "${nodeSrc}" -C "$appDir/node"
    tar -xzf "${piEnvSrc}" -C "$appDir/pi-env"

    chmod +x \
      "$appDir/bin/pi-roam" \
      "$appDir/node/bin/node" \
      "$appDir/node/bin/esbuild" \
      "$appDir/pi-env/pi-env-linux-x64/pi-env"

    ln -s "$appDir/bin/pi-roam" "$out/bin/pi-roam"
    ln -s "$appDir/pi-env/pi-env-linux-x64/pi-env" "$out/bin/pi-env"

    runHook postInstall
  '';

  meta = with lib; {
    description = "Pi Roam: open-source agentic workspace and server";
    homepage = "https://pi.dev/roam";
    platforms = [ "x86_64-linux" ];
    mainProgram = "pi-roam";
  };
}
