{ ... }:

{
  imports = [
    ./alertmanager.nix
    ./grafana.nix
    ./prometheus.nix
    ./tailscale-exporter.nix
  ];
}
