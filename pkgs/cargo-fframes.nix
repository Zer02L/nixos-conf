{ lib
, rustPlatform
, callPackage
, sources ? callPackage ../_sources/generated.nix { }
}:

let
  fframes-src = sources.fframes;
in
rustPlatform.buildRustPackage {
  pname = "cargo-fframes";
  inherit (fframes-src) version src;

  cargoHash = "sha256-KILo+sY7YajooGMdAfF8ZUoq3k/segxi4E3sOnIiHJI=";

  cargoBuildFlags = [ "-p" "cargo-fframes" ];
  doCheck = false;

  meta = with lib; {
    description = "CLI project generator for the fframes programmatic video rendering framework";
    homepage = "https://github.com/dmtrKovalenko/fframes";
    changelog = "https://github.com/dmtrKovalenko/fframes/releases/tag/v${fframes-src.version}";
    license = licenses.mit;
    mainProgram = "cargo-fframes";
  };
}
