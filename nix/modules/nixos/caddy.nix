{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.caddy;
in
{
  options.caddy = lib.mkOption {
    type = lib.types.attrsOf lib.types.port;
    default = { };
  };

  config = lib.mkIf (cfg != { }) {
    sops.secrets.cloudflareApiToken = { };

    sops.templates."caddy-env" = {
      content = ''
        CF_API_TOKEN=${config.sops.placeholder.cloudflareApiToken}
      '';
      restartUnits = [ "caddy.service" ];
    };

    services.caddy = {
      enable = true;
      package = inputs.nixpkgs-caddy.legacyPackages.${pkgs.stdenv.hostPlatform.system}.caddy.withPlugins {
        plugins = [ "github.com/caddy-dns/cloudflare@v0.2.4" ];
        # Run `nix build .#nixosConfigurations.<host>.config.services.caddy.package` to get the correct hash
        hash = "sha256-bzMqxWTqrJ1skZmRTXyEMCKStXpljbqe5r0Ve2cnBfM=";
      };
      globalConfig = ''
        acme_dns cloudflare {env.CF_API_TOKEN}
        admin 127.0.0.1:2019
        metrics
      '';
      virtualHosts = lib.mapAttrs' (name: port: {
        name = "${name}.mishok13.me";
        value.extraConfig = ''
          reverse_proxy localhost:${toString port}
        '';
      }) cfg;
      extraConfig = ''
        :2019 {
          @metrics {
            remote_ip private_ranges 100.64.0.0/10
          }
          handle @metrics {
            metrics /metrics
          }
          handle {
            respond "Forbidden" 403
          }
        }
      '';
    };

    systemd.services.caddy.serviceConfig.EnvironmentFile = config.sops.templates."caddy-env".path;

    networking.firewall.allowedTCPPorts = [
      80
      443
      2019
    ];
  };
}
