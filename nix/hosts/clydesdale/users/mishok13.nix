{ flake, ... }:

{
  imports = [
    flake.homeModules.linux-desktop
    flake.homeModules.restic-server
  ];
}
