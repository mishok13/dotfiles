{
  config,
  lib,
  pkgs,
  ...
}:

let
  targetsDir = "/etc/prometheus/targets";
in
{
  sops.secrets.hassToken = {
    owner = "prometheus";
    group = "prometheus";
  };

  services.prometheus.exporters.blackbox = {
    enable = true;
    configFile = pkgs.writeText "blackbox.yml" ''
      modules:
        http_2xx:
          prober: http
          timeout: 5s
          http:
            preferred_ip_protocol: ip4
            fail_if_not_ssl: true
        tcp_ssh:
          prober: tcp
          timeout: 5s
          tcp:
            preferred_ip_protocol: ip4
            query_response:
              - expect: "^SSH-2.0-"
    '';
  };

  services.prometheus = {
    enable = true;
    port = 9090;
    webExternalUrl = "https://prometheus.mishok13.me";
    checkConfig = "syntax-only";

    globalConfig = {
      scrape_interval = "30s";
    };

    alertmanagers = [
      {
        scheme = "http";
        static_configs = [
          {
            targets = [ "localhost:${toString config.services.prometheus.alertmanager.port}" ];
          }
        ];
      }
    ];

    rules = [
      ''
        groups:
          - name: instance_health
            rules:
              - alert: InstanceDown
                expr: up == 0
                for: 5m
                labels:
                  severity: critical
                annotations:
                  summary: "Instance {{ $labels.instance }} down"
                  description: "{{ $labels.instance }} of job {{ $labels.job }} has been down for more than 5 minutes."

          - name: blackbox
            rules:
              - alert: BlackboxProbeFailed
                expr: probe_success == 0
                for: 5m
                labels:
                  severity: critical
                annotations:
                  summary: "Probe failed for {{ $labels.instance }}"
                  description: "Probe for {{ $labels.instance }} has been failing for more than 5 minutes."

          - name: node
            rules:
              - alert: HighCpuUsage
                expr: 100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100) > 90
                for: 10m
                labels:
                  severity: warning
                annotations:
                  summary: "High CPU usage on {{ $labels.instance }}"
                  description: "CPU usage on {{ $labels.instance }} has been above 90% for more than 10 minutes."

              - alert: FilesystemAlmostFull
                expr: (node_filesystem_avail_bytes{fstype!~"tmpfs|nfs|ramfs",mountpoint!~"/boot|/boot/.+"} / node_filesystem_size_bytes{fstype!~"tmpfs|nfs|ramfs",mountpoint!~"/boot|/boot/.+"}) * 100 < 15
                for: 10m
                labels:
                  severity: warning
                annotations:
                  summary: "Filesystem almost full on {{ $labels.instance }}"
                  description: "Filesystem {{ $labels.mountpoint }} on {{ $labels.instance }} has less than 15% free space."

          - name: systemd
            rules:
              - alert: SystemdUnitFailed
                expr: node_systemd_unit_state{state="failed"} == 1
                for: 5m
                labels:
                  severity: warning
                annotations:
                  summary: "{{ $labels.name }} failed on {{ $labels.instance }}"
                  description: "systemd unit {{ $labels.name }} on {{ $labels.instance }} is in failed state."

          - name: tls
            rules:
              - alert: TLSCertExpiringSoon
                expr: (probe_ssl_earliest_cert_expiry - time()) / 86400 < 21
                for: 1h
                labels:
                  severity: warning
                annotations:
                  summary: "TLS cert about to expire: {{ $labels.instance }} "
                  description: "TLS certificate for {{ $labels.instance }} expires in {{ $value | printf \"%.1f\" }} days."

              - alert: TLSCertExpired
                expr: (probe_ssl_earliest_cert_expiry - time()) <= 0
                for: 5m
                labels:
                  severity: critical
                annotations:
                  summary: "TLS cert expired: {{ $labels.instance }}"
                  description: "TLS certificate for {{ $labels.instance }} has expired"

          - name: backups
            rules:
              - alert: OffsiteBackupStale
                expr: time() - restic_offsite_last_success_timestamp_seconds > 36 * 3600
                for: 30m
                labels:
                  severity: critical
                annotations:
                  summary: "Off-site backup stale on {{ $labels.instance }}"
                  description: "No successful off-site backup on {{ $labels.instance }} for over 36 hours."

              - alert: OffsiteBackupMissing
                expr: count(restic_offsite_last_success_timestamp_seconds) < 3 or absent(restic_offsite_last_success_timestamp_seconds)
                for: 2h
                labels:
                  severity: critical
                annotations:
                  summary: "Off-site backup metric missing"
                  description: "Fewer than 3 hosts report an off-site backup timestamp."

              - alert: StorageboxAlmostFull
                expr: storagebox_used_bytes / storagebox_size_bytes > 0.8
                for: 1h
                labels:
                  severity: warning
                annotations:
                  summary: "Storage box over 80% full"
                  description: "Storage box uses {{ $value | humanizePercentage }} of its quota."

              - alert: StorageboxMetricsStale
                expr: time() - storagebox_last_collect_timestamp_seconds > 3 * 3600 or absent(storagebox_last_collect_timestamp_seconds)
                for: 30m
                labels:
                  severity: warning
                annotations:
                  summary: "Storage box usage metrics stale"
                  description: "No storage box usage reading for over 3 hours. Check journalctl -u storagebox-metrics on tiniboi."

          - name: tailscale
            rules:
              - alert: TailscaleDeviceAdded
                expr: time() - tailscale_devices_created_timestamp < 3600
                labels:
                  severity: info
                  notify: once
                annotations:
                  summary: "New tailnet device: {{ $labels.name }}"
                  description: "{{ $labels.hostname }} ({{ $labels.os }}, user {{ $labels.user }}) joined the tailnet."

              - alert: TailscaleDeviceRemoved
                expr: |
                  (
                    last_over_time(tailscale_devices_created_timestamp[2h])
                    unless on(id) tailscale_devices_created_timestamp
                  )
                  and on() (tailscale_scrape_collector_success{collector="devices"} == 1)
                for: 5m
                labels:
                  severity: warning
                  notify: once
                annotations:
                  summary: "Device removed from tailnet: {{ $labels.name }}"
                  description: "{{ $labels.hostname }} ({{ $labels.os }}, user {{ $labels.user }}) is no longer in the tailnet."

              - alert: TailscaleExporterFailing
                expr: tailscale_scrape_collector_success{collector="devices"} == 0
                for: 15m
                labels:
                  severity: warning
                annotations:
                  summary: "tailscale-exporter cannot list devices"
                  description: "Check OAuth client/secret and journalctl -u prometheus-tailscale-exporter on tiniboi."
      ''
    ];

    scrapeConfigs = [
      {
        job_name = "tailscale";
        scrape_interval = "60s";
        static_configs = [
          {
            targets = [ "127.0.0.1:9250" ];
          }
        ];
      }
      {
        job_name = "caddy";
        file_sd_configs = [
          {
            files = [ "${targetsDir}/caddy.json" ];
          }
        ];
      }
      {
        job_name = "nodes";
        file_sd_configs = [
          {
            files = [ "${targetsDir}/nodes.json" ];
          }
        ];
      }
      {
        job_name = "gpus";
        static_configs = [
          {
            targets = [ "beafiboi:9400" ];
          }
        ];
      }
      {
        job_name = "blocky";
        static_configs = [
          {
            targets = [
              "bigboi:4000"
              "tiniboi:4000"
            ];
          }
        ];
      }
      {
        job_name = "harmonia";
        scheme = "https";
        static_configs = [
          {
            targets = [ "nix-cache.mishok13.me" ];
          }
        ];
      }
      {
        job_name = "blackbox";
        metrics_path = "/probe";
        params = {
          module = [ "http_2xx" ];
        };
        static_configs = [
          {
            targets = [
              "https://mishok13.me"
              "https://mishkovskyi.net"
              "https://hass.mishok13.me"
              "https://grafana.mishok13.me"
              "https://prometheus.mishok13.me"
              "https://immich.mishok13.me"
            ];
          }
        ];
        relabel_configs = [
          {
            source_labels = [ "__address__" ];
            target_label = "__param_target";
          }
          {
            source_labels = [ "__param_target" ];
            target_label = "instance";
          }
          {
            target_label = "__address__";
            replacement = "127.0.0.1:9115";
          }
        ];
      }
      {
        job_name = "blackbox_tcp";
        metrics_path = "/probe";
        params = {
          module = [ "tcp_ssh" ];
        };
        static_configs = [
          {
            targets = [ "u756880.your-storagebox.de:23" ];
          }
        ];
        relabel_configs = [
          {
            source_labels = [ "__address__" ];
            target_label = "__param_target";
          }
          {
            source_labels = [ "__param_target" ];
            target_label = "instance";
          }
          {
            target_label = "__address__";
            replacement = "127.0.0.1:9115";
          }
        ];
      }
      {
        job_name = "blackbox_exporter";
        static_configs = [
          {
            targets = [ "127.0.0.1:9115" ];
          }
        ];
      }
      {
        job_name = "hass";
        scrape_interval = "60s";
        metrics_path = "/api/prometheus";
        bearer_token_file = config.sops.secrets.hassToken.path;
        scheme = "https";
        static_configs = [
          {
            targets = [ "hass.mishok13.me" ];
          }
        ];
      }
    ];
  };

  environment.etc."prometheus/targets/.keep".text = "";

  networking.firewall.allowedTCPPorts = [ 9090 ];

  systemd.services.prometheus-tailscale-targets = {
    description = "Update Prometheus targets from Tailscale";
    after = [
      "prometheus.service"
      "tailscaled.service"
    ];
    requires = [
      "prometheus.service"
      "tailscaled.service"
    ];
    serviceConfig.Type = "oneshot";
    path = [
      pkgs.tailscale
      pkgs.uv
    ];
    script = ''
      status="$(tailscale status --json)"
      sd=${./prometheus/tailscale_prometheus_sd.py}
      uv run "$sd" --port 9100 --tag tag:homelab --tag tag:server <<< "$status" > ${targetsDir}/nodes.json.tmp
      uv run "$sd" --port 2019 --tag tag:caddy <<< "$status" > ${targetsDir}/caddy.json.tmp
      mv ${targetsDir}/nodes.json.tmp ${targetsDir}/nodes.json
      mv ${targetsDir}/caddy.json.tmp ${targetsDir}/caddy.json
    '';
  };

  systemd.timers.prometheus-tailscale-targets = {
    description = "Update Prometheus targets from Tailscale every 5 minutes";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "1min";
      OnUnitActiveSec = "5min";
    };
  };

}
