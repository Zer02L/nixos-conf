{ lib
, callPackage
, mkTauriAppImage ? callPackage ./mkTauriAppImage.nix { }
, sources ? callPackage ../_sources/generated.nix { }
}:

let
  inherit (sources.a0lite-app) pname version src;
in
mkTauriAppImage {
  inherit pname version src;

  meta = with lib; {
    description = "Agent Zero Lite desktop app";
    homepage = "https://www.agent-zero.ai/p/lite/";
    license = licenses.mit;
  };
}
