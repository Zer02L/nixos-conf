{ lib
, xz
, zlib
, callPackage
, mkTauriAppImage ? callPackage ./mkTauriAppImage.nix { }
, sources ? callPackage ../_sources/generated.nix { }
}:

let
  inherit (sources.skills-manager) pname version src;
in
mkTauriAppImage {
  inherit pname version src;

  extraBins = [ "skills-manager-cli" ];

  extraBuildInputs = [
    xz
    zlib
  ];

  meta = with lib; {
    description = "One app to manage AI agent skills across all your coding tools";
    homepage = "https://skillsmanager.dev";
    license = licenses.mit;
  };
}
