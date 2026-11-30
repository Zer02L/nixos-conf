{ lib
, alsa-lib
, blas
, callPackage
, mkTauriAppImage ? callPackage ./mkTauriAppImage.nix { }
, sources ? callPackage ../_sources/generated.nix { }
}:

let
  inherit (sources.pandacode) pname version src;
in
mkTauriAppImage {
  inherit pname version src;

  resourceDirs = [ "PandaCode" ];

  extraBuildInputs = [
    alsa-lib
    blas
  ];

  meta = with lib; {
    description = "PandaCode: a calm desktop workspace for coding agents";
    homepage = "https://github.com/aicodeking/pandacode";
    license = licenses.mit;
  };
}
