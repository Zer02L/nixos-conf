{ lib, ... }:
{
  # Отключаем SDDM (из plasma.nix), чтобы не конфликтовал с greetd/noctalia-greeter
  services.displayManager.sddm.enable = lib.mkForce false;

  services.displayManager.noctalia-greeter = {
    enable = true;
    passwordlessSyncUsers = [ "zerg" ];
    settings = {
      user = {
        default = "zerg";
      };
      session = {
        default = "umbriel";
      };
    };
  };
}
