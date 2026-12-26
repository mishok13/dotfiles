{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.offsiteBackup;
  hostname = config.networking.hostName;
  promDir = "/var/lib/prometheus-node-exporter-text";
  writeMetric = pkgs.writeShellScript "restic-offsite-metric" ''
    echo "restic_offsite_last_success_timestamp_seconds $(date +%s)" > ${promDir}/restic_offsite.prom.tmp
    mv ${promDir}/restic_offsite.prom.tmp ${promDir}/restic_offsite.prom
  '';
in
{
  options.offsiteBackup = {
    subAccount = lib.mkOption { type = lib.types.str; };
    paths = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
    };
    exclude = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
    };
    onCalendar = lib.mkOption { type = lib.types.str; };
    requiresMountsFor = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
    };
  };

  config = lib.mkIf (cfg.paths != [ ]) {
    sops.secrets."resticOffsite/${hostname}/password" = { };
    sops.secrets."resticOffsite/${hostname}/sshKey" = {
      format = "binary";
      sopsFile = ../../../secrets/restic-offsite-${hostname}-ssh-key.pem;
      mode = "0600";
    };

    programs.ssh.knownHosts.storagebox = {
      hostNames = [ "[u756880.your-storagebox.de]:23" ];
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIICf9svRenC/PLKIL9nk6K/pxQgoiFC41wTNvoIncOxs";
    };

    programs.ssh.extraConfig = ''
      Host storagebox-offsite
        HostName u756880.your-storagebox.de
        User ${cfg.subAccount}
        Port 23
        IdentityFile ${config.sops.secrets."resticOffsite/${hostname}/sshKey".path}
        IdentitiesOnly yes
    '';

    services.restic.backups.offsite = {
      repository = "sftp:storagebox-offsite:/home/restic";
      passwordFile = config.sops.secrets."resticOffsite/${hostname}/password".path;
      initialize = true;
      paths = cfg.paths;
      exclude = cfg.exclude;
      timerConfig = {
        OnCalendar = cfg.onCalendar;
        Persistent = true;
      };
      pruneOpts = [
        "--keep-daily 7"
        "--keep-weekly 4"
        "--keep-monthly 6"
      ];
      checkOpts = [ "--read-data-subset=2%" ];
    };

    systemd.services.restic-backups-offsite = {
      unitConfig.RequiresMountsFor = cfg.requiresMountsFor;
      serviceConfig.ExecStartPost = writeMetric;
    };
  };
}
