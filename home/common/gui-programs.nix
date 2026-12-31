{ config
, lib
, pkgs
, pkgs-stable
, inputs
, ...
}:
{
  home.packages = (
    with pkgs;
    [

      # media
      ytm-rs # Aeri — native YouTube Music client (grapedjuice/ytm-rs via nvfetcher)
      mpv
      obs-studio
      obs-studio-plugins.obs-vkcapture # захват игр (Vulkan/OpenGL) на Wayland

      # network
      v2rayn
      telegram-desktop

      # productivity
      handy
      super-productivity
      obsidian

      # browsers (nvfetcher)
      # brave настроен в modules/programs/chromium.nix (с обёрткой и флагами Wayland)
      brave-origin

      # editors
      zed-editor
      # rscode (rokartur/rscode via nvfetcher)
      rscode

      # purpleflow (PurpleSchool/purpleflow via nvfetcher)
      purpleflow
      #
      # opencode-desktop
      # opencode

      # orca ai / orca-ide (stablyai/orca via nvfetcher)
      orca-ai

      # skills-manager (xingkongliang/skills-manager via nvfetcher)
      skills-manager

      # pandacode (aicodeking/pandacode via nvfetcher)
      pandacode

      # Agent Zero Lite desktop app (agent0ai/a0lite-app via nvfetcher)
      a0lite-app

      # artcraft-launcher (storytold/craft-launcher via nvfetcher)
      artcraft-launcher

      godot
      blender
      creabim

      protonup-rs

      qbittorrent

      vesktop

      amnezia-vpn

      r2modman
      # amethyst-mod-manager (ChrisDKN/Amethyst-Mod-Manager via nvfetcher)
      amethyst-mod-manager
      # antigravity-manager (lbjlaq/Antigravity-Manager via nvfetcher)
      antigravity-manager
      # kiri container runtime (libracoder/kiri via nvfetcher)
      kiri
      # bottles
      lutris
    ]
    ++ (with pkgs-stable; [
      # стабильные версии
      activitywatch
      audacity
    ])
  );
}
