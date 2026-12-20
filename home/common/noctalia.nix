{ inputs, lib, ... }:
{
  imports = [ inputs.luciole.homeModules.default ];

  programs.luciole.enable = true;

  programs.noctalia = {
    enable = true;

    # config.toml теперь живой и приходит из dotfiles/noctalia/config.toml
    # через mkOutOfStoreSymlink. Stylix-таргет всё ещё задаёт customPalettes и
    # programs.noctalia.settings, поэтому принудительно очищаем settings, чтобы
    # home-manager не генерировал конфликтующий ~/.config/noctalia/config.toml.
    settings = lib.mkForce { };
  };
}
