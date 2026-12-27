{
  config,
  pkgs,
  ...
}:

{
  home.stateVersion = "25.05";

  home.sessionVariables = {
    ANSIBLE_NOCOWS = "1";
    EDITOR = "hx";
  };

  programs.home-manager.enable = true;

  news.display = "silent";
}
