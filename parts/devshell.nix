{ ... }: {
  perSystem = { pkgs, ... }: {
    devShells.default = pkgs.mkShell {
      packages = with pkgs; [
        nixpkgs-fmt # Nix formatter
        statix # Nix linter
        sops # Secrets management
      ];
    };
  };
}
