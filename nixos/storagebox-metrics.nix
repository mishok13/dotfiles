{ pkgs, ... }:

let
  promDir = "/var/lib/prometheus-node-exporter-text";
  collect = pkgs.writeShellApplication {
    name = "storagebox-metrics";
    runtimeInputs = [
      pkgs.openssh
      pkgs.gawk
      pkgs.coreutils
    ];
    text = ''
      usage=$(ssh -o BatchMode=yes -o ConnectTimeout=30 storagebox-offsite df -B1)
      metrics=$(echo "$usage" | awk 'NR == 2 { print "storagebox_size_bytes " $2; print "storagebox_used_bytes " $3; print "storagebox_avail_bytes " $4 }')
      test -n "$metrics"
      {
        echo "$metrics"
        echo "storagebox_last_collect_timestamp_seconds $(date +%s)"
      } > ${promDir}/storagebox.prom.tmp
      mv ${promDir}/storagebox.prom.tmp ${promDir}/storagebox.prom
    '';
  };
in
{
  systemd.services.storagebox-metrics = {
    description = "Collect Hetzner storage box disk usage";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${collect}/bin/storagebox-metrics";
    };
  };

  systemd.timers.storagebox-metrics = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "hourly";
      Persistent = true;
      RandomizedDelaySec = "5m";
    };
  };
}
