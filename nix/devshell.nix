{ pkgs, ... }:

pkgs.mkShellNoCC {
  packages = [
    pkgs.just
    pkgs.nixfmt
    pkgs.prek
    pkgs.prettier
    pkgs.sops
  ];
}
