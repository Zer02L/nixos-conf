{ config
, lib
, pkgs
, inputs
, ...
}:
{
  imports = [
    # System role
    ../../profiles/workstation.nix

    # Hardware drivers
    ../../profiles/hardware/nvidia.nix

    # Workload mixins
    ../../profiles/mixins/gaming.nix
    ../../profiles/mixins/ai.nix

    # Storage & hardware configuration
    ./disko.nix
    ./hardware-configuration.nix
  ];

  # временно
  documentation.enable = false;
  documentation.man.enable = false;

  boot.kernelPackages = pkgs.linuxPackages_latest;
  boot.loader.systemd-boot.memtest86.enable = true;

  networking.hostName = "zerg";

  services.custom-zapret.interfaces = [
    "enp6s0"
    "wlp5s0"
  ];

  services.comfyui-podman = {
    enable = true;
    autoStart = false; # запуск по требованию через comfy start (или systemctl --user start comfyui)
  };
}
