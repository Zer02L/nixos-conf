{ ... }: {
  # MangoHud — оверлей производительности
  # HUD скрыт по умолчанию, показывается по Shift+F12
  home.file.".config/MangoHud/MangoHud.conf".text = ''
    no_display
    fps_limit_method=early
    fps_limit=0,60
    toggle_fps_limit=Shift_L+F1
  '';
}
