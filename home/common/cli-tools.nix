{ config
, lib
, pkgs
, ...
}:
{
  home.packages = with pkgs; [

    aria2

    atuin
    eza
    fzf
    btop
    fastfetch
    starship
    zoxide

    # Цветной вывод команд. Нужен бинарник `grc` — fish-плагин
    # pkgs.fishPlugins.grc (см. common/shell.nix) ставит только
    # обёртки-функции и сам grc не содержит.
    grc

    zapret
    zrok

    herdr

    nps

    unzip

    # Oh My Pi (omp) AI coding agent
    omp

    # OpenCode CLI - AI coding agent for the terminal
    opencode

    # Agent Zero Lite CLI (a0lite / a0)
    a0lite

    # Pi Roam server and machine agent (pi-roam / pi-env)
    pi-roam

    # Wails v3 desktop app CLI (Go + GTK4/WebKitGTK 6.0)
    wails3
  ];
}
