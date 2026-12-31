{ config
, lib
, pkgs
, ...
}:
{
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    trusted-users = [
      "root"
      "zerg"
      "@wheel"
    ];
    accept-flake-config = true;
    substituters = [
      "https://cache.nixos.org/"
      "https://nix-community.cachix.org"
      "https://umbriel.cachix.org"
      "https://noctalia.cachix.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "umbriel.cachix.org-1:JfNq/2yg2S6D6z4Z2dVSZrZlDPQTKtexB6GAVLD98nw="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
    ];
  };

  nixpkgs.config = {
    allowUnfree = true;
  };

  environment.systemPackages = [
    pkgs.cachix
  ];

  # nh — Nix Helper
  programs.nh = {
    enable = true;
    clean.enable = true;
    clean.extraArgs = "--keep-since 3d --keep 3";
    flake = "/home/zerg/nixos-conf";
  };

  # Karing appimage
  programs.appimage = {
    enable = true;
    binfmt = true; # Регистрирует AppImage в binfmt_misc[reference:7]
    package = pkgs.appimage-run.override {
      extraPkgs =
        pkgs: with pkgs; [
          # Сюда добавляете библиотеки, которых не хватает вашей программе

          # и другие...
          libepoxy
          zstd
        ];
    };
  };
}
