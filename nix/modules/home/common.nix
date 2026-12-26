{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

{
  nixpkgs.overlays = [
    (
      _final: prev:
      let
        stable = inputs.nixpkgs-stable.legacyPackages.${prev.stdenv.hostPlatform.system};
      in
      {
        inherit (stable) emacs emacsPackagesFor azure-cli;
      }
    )
  ];

  home.stateVersion = "25.05";

  home.sessionVariables = {
    ANSIBLE_NOCOWS = "1";
    EDITOR = "hx";
  };

  programs.home-manager.enable = true;

  news.display = "silent";

  nixpkgs.config.allowUnfreePredicate =
    pkg:
    builtins.elem (lib.getName pkg) [
      "claude-code"
      "copilot-language-server"
      "helvetica-neue-lt-std"
    ];

}
