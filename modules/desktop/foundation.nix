{ lib, ... }: {
  # Общий фундамент для всех DE/WM (XWayland, порталы, шрифты)
  services.xserver.enable = true;

  # Secret Service (org.freedesktop.secrets) для libsecret/secret-tool:
  # Electron-приложения (в т.ч. antigravity-manager) иначе не могут сохранить токены.
  # Polkit-агент встроен в Noctalia (shell.polkit_agent = true).
  services.gnome.gnome-keyring.enable = true;

  # GVfs для корзины и удалённых ФС (sftp://, smb://, WebDAV) в Luciole и др.
  services.gvfs.enable = true;
}
