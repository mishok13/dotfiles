{ pkgs, ... }:

{
  programs.docker-cli = {
    enable = true;
    settings = {
      auths = {
        "ghcr.io" = { };
        "gnvasandbox.azurecr.io" = { };
        "gnvatest.azurecr.io" = { };
        "gnvapreprod.azurecr.io" = { };
        "shellgeneva.azurecr.io" = { };
      };
    };
  };

  home.packages = [
    pkgs.docker-credential-helpers
  ];
}
