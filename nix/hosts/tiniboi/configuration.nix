{ flake, ... }:

{
  imports = [
    flake.nixosModules.common
    flake.nixosModules.remote-builder
    flake.nixosModules.build-offload
    flake.nixosModules.nfs
    flake.nixosModules.blocky
    flake.nixosModules.caddy
    flake.nixosModules.monitoring
    flake.nixosModules.syncthing
    ./services.nix
    ./hardware-configuration.nix
  ];

  networking.hostName = "tiniboi";
  system.stateVersion = "25.05";

  caddy = {
    grafana = 3000;
    prometheus = 9090;
    rss = 8080;
    atuin = 8888;
  };

  offsiteBackup = {
    subAccount = "u756880-sub5";
    paths = [ "/var/backup/postgresql" ];
    onCalendar = "*-*-* 03:00:00";
  };
}
