{ config, pkgs, ... }:

{
  sops.secrets.tailscaleExporterClientId = { };
  sops.secrets.tailscaleExporterClientSecret = { };

  sops.templates."tailscale-exporter-env".content = ''
    TAILSCALE_OAUTH_CLIENT_ID=${config.sops.placeholder.tailscaleExporterClientId}
    TAILSCALE_OAUTH_CLIENT_SECRET=${config.sops.placeholder.tailscaleExporterClientSecret}
    TAILSCALE_TAILNET=-
  '';

  systemd.services.prometheus-tailscale-exporter = {
    description = "Prometheus exporter for Tailscale API";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    restartTriggers = [ config.sops.templates."tailscale-exporter-env".content ];
    serviceConfig = {
      ExecStart = "${pkgs.prometheus-tailscale-exporter}/bin/tailscale-exporter --listen-address 127.0.0.1:9250";
      EnvironmentFile = config.sops.templates."tailscale-exporter-env".path;
      DynamicUser = true;
      Restart = "on-failure";
      RestartSec = "10s";
    };
  };
}
