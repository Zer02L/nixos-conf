{ lib, ... }:
let
  listenAddr = "127.0.0.1:4200";
in
{
  services.ncro = {
    enable = true;
    settings = {
      server = {
        listen = listenAddr;
      };
      upstreams = [
        {
          url = "https://cache.nixos.org";
          priority = 10;
          public_key = "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=";
        }
        {
          url = "https://nix-community.cachix.org";
          priority = 20;
          public_key = "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=";
        }
        {
          url = "https://umbriel.cachix.org";
          priority = 30;
          public_key = "umbriel.cachix.org-1:JfNq/2yg2S6D6z4Z2dVSZrZlDPQTKtexB6GAVLD98nw=";
        }
        {
          url = "https://noctalia.cachix.org";
          priority = 40;
          public_key = "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4=";
        }
      ];
    };
  };

  # Маршрутизируем все кэши через локальный ncro.
  # cache.nixos.org оставлен как fallback на случай недоступности сервиса ncro.
  nix.settings.substituters = lib.mkForce [
    "http://${listenAddr}"
    "https://cache.nixos.org/"
  ];
}
