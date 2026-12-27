{ pkgs, ... }:

let
  isMacOS = pkgs.stdenv.hostPlatform.isDarwin;
in
{
  programs = {
    mise = {
      enable = true;
      enableFishIntegration = true;
    };

    fish.shellAbbrs = {
      kns = "kubens";
      kx = "kubectx";
      k = "kubectl";
      kgp = "kubectl get pods";
    };

    kubecolor.enable = true;
    k9s.enable = true;
    nushell = {
      enable = true;
      loadSessionVariables = true;
    };

    docker-cli = {
      enable = true;
      settings = {
        auths = {
          "ghcr.io" = { };
          "gnvasandbox.azurecr.io" = { };
          "gnvatest.azurecr.io" = { };
          "gnvapreprod.azurecr.io" = { };
          "shellgeneva.azurecr.io" = { };
        };
        credsStore = if isMacOS then "osxkeychain" else "secretservice";
      };
    };
  };

  services.colima.enable = isMacOS;

  home.packages = [
    pkgs.age
    pkgs.age-plugin-yubikey
    pkgs.apm-cli
    pkgs.cabal-install
    pkgs.clang
    pkgs.dive
    pkgs.docker-buildx
    pkgs.docker-client
    pkgs.docker-compose
    pkgs.docker-credential-helpers
    pkgs.harper
    pkgs.hcloud
    pkgs.hledger
    pkgs.hyperfine
    pkgs.ispell
    pkgs.krew
    pkgs.kubectl
    pkgs.kubectx
    pkgs.kubelogin
    pkgs.nixfmt
    pkgs.nixos-rebuild
    pkgs.nodejs
    pkgs.nurl
    pkgs.pre-commit
    pkgs.prek
    pkgs.rustup
    pkgs.sops
    pkgs.stern
    pkgs.stow
    pkgs.tofu-ls
    pkgs.trivy
    pkgs.trufflehog
    pkgs.typst
    pkgs.typstyle
    pkgs.uiua
    pkgs.watchexec
    pkgs.yubikey-manager
    pkgs.zola
  ];
}
