# Config used for servers (homelab and cloud alike)

{
  config,
  pkgs,
  lib,
  ...
}:

{
  imports = [
    ./common.nix
    ./terminal
  ];
}
