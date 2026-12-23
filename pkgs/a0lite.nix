{ lib
, python3Packages
, callPackage
, sources ? callPackage ../_sources/generated.nix { }
}:

let
  inherit (sources.a0lite) pname version src;
in
python3Packages.buildPythonApplication {
  inherit pname version src;
  pyproject = true;

  build-system = [
    python3Packages.hatchling
  ];

  # Zero runtime dependencies (Python 3.12+ stdlib only)
  dependencies = [ ];

  doCheck = false;

  meta = with lib; {
    description = "Agent Zero Lite - minimal, extensible terminal AI agent";
    homepage = "https://www.agent-zero.ai/p/lite/";
    license = licenses.mit;
    mainProgram = "a0lite";
  };
}
