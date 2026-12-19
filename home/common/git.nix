{ config, pkgs, ... }: {
  programs.git = {
    enable = true;
    settings = {
      user.name = "z";
      user.email = "z@example.org";
      include.path = "~/.config/git/config-dotfiles";
      core.askPass = "";
      credential."https://github.com".helper = [ "" "!${pkgs.gh}/bin/gh auth git-credential" ];
      credential."https://gist.github.com".helper = [ "" "!${pkgs.gh}/bin/gh auth git-credential" ];
    };
  };
}
