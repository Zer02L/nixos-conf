{ ... }:
{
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
