{
  config,
  lib,
  pkgs,
  ...
}:

{
  imports = [
    ./common.nix
    ./user.nix
    ./remote-builder.nix
    ./build-offload.nix
    ./nfs.nix
    ./blocky.nix
    ./caddy.nix
    ./tiniboi/services.nix
    ./alertmanager.nix
    ./grafana.nix
    ./prometheus.nix
    ./tailscale-exporter.nix
    ./storagebox-metrics.nix
    ./syncthing.nix
    ./tiniboi/hardware-configuration.nix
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
