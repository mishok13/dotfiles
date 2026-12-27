{
  config,
  pkgs,
  flake,
  ...
}:

{
  imports = [
    flake.nixosModules.common
    flake.nixosModules.remote-builder
    flake.nixosModules.blocky
    flake.nixosModules.caddy
    ./cache.nix
    ./hardware-configuration.nix
  ];

  networking.hostName = "bigboi";

  caddy = {
    radarr = 7878;
    sonarr = 8989;
    prowlarr = 9696;
    transmission = 9091;
    immich = 2283;
  };

  services.gitlab-runner.services.default.registrationFlags = [ "--docker-devices /dev/kvm" ];

  services.nfs.server = {
    enable = true;
    exports = ''
      /mnt/media/share 100.64.0.0/10(rw,no_subtree_check,fsid=0) 192.168.0.0/24(rw,no_subtree_check,fsid=0)
      /mnt/media 100.64.0.0/10(ro,no_subtree_check,fsid=1) 192.168.0.0/24(ro,no_subtree_check,fsid=1)
    '';
  };

  networking.firewall.allowedTCPPorts = [
    2049
    7878
    8989
    9091
    9696
    51413
  ];
  networking.firewall.allowedUDPPorts = [
    2049
    51413
  ];

  services.postgresql = {
    package = pkgs.postgresql_17;
    initdbArgs = [
      "--data-checksums"
      "--allow-group-access"
    ];
  };

  services.immich = {
    enable = true;
    mediaLocation = "/mnt/media/immich";
    accelerationDevices = [ "/dev/dri/renderD128" ];
    settings = {
      backup.database.cronExpression = "30 20 * * *";
      server.externalDomain = "https://immich.mishok13.me";
      ffmpeg = {
        accel = "vaapi";
        accelDecode = true;
        preset = "medium";
        targetResolution = "original";
        targetVideoCodec = "hevc";
        acceptedVideoCodecs = [
          "hevc"
          "h264"
        ];
      };
    };
  };
  users.users.immich.extraGroups = [
    "video"
    "render"
  ];
  hardware.graphics.enable = true;
  systemd.services.immich-server.unitConfig.RequiresMountsFor = [ "/mnt/media/immich" ];

  sops.secrets.resticImmichPassword = { };
  sops.secrets.resticRestPassword = { };
  sops.templates."restic-immich-env".content = ''
    RESTIC_REST_USERNAME=bigboi
    RESTIC_REST_PASSWORD=${config.sops.placeholder.resticRestPassword}
  '';

  services.restic.backups.immich = {
    repository = "rest:http://100.99.75.13:8000/bigboi/immich";
    passwordFile = config.sops.secrets.resticImmichPassword.path;
    environmentFile = config.sops.templates."restic-immich-env".path;
    initialize = true;
    paths = [ "/mnt/media/immich" ];
    exclude = [ "/mnt/media/immich/thumbs" ];
    timerConfig = {
      OnCalendar = "21:00";
      Persistent = true;
    };
    pruneOpts = [
      "--keep-daily 7"
      "--keep-weekly 4"
      "--keep-monthly 6"
    ];
    checkOpts = [ "--read-data-subset=2%" ];
  };
  systemd.services.restic-backups-immich.unitConfig.RequiresMountsFor = [ "/mnt/media/immich" ];

  offsiteBackup = {
    subAccount = "u756880-sub1";
    paths = [
      "/mnt/media/immich/upload"
      "/mnt/media/immich/library"
      "/mnt/media/immich/profile"
      "/mnt/media/immich/backups"
    ];
    onCalendar = "*-*-* 23:00:00";
    requiresMountsFor = [ "/mnt/media/immich" ];
  };

  fileSystems."/downloads" = {
    device = "/mnt/media/downloads";
    fsType = "none";
    options = [
      "bind"
      "x-systemd.requires-mounts-for=/mnt/media"
    ];
  };
  fileSystems."/watch" = {
    device = "/mnt/media/transmission/watch";
    fsType = "none";
    options = [
      "bind"
      "x-systemd.requires-mounts-for=/mnt/media"
    ];
  };
  fileSystems."/tv" = {
    device = "/mnt/media/tv";
    fsType = "none";
    options = [
      "bind"
      "x-systemd.requires-mounts-for=/mnt/media"
    ];
  };
  fileSystems."/movies" = {
    device = "/mnt/media/movies";
    fsType = "none";
    options = [
      "bind"
      "x-systemd.requires-mounts-for=/mnt/media"
    ];
  };

  services.transmission = {
    enable = true;
    user = "mishok13";
    group = "users";
    settings = {
      download-dir = "/downloads/complete";
      incomplete-dir = "/downloads/incomplete";
      incomplete-dir-enabled = true;
      watch-dir = "/watch";
      watch-dir-enabled = true;

      peer-port = 51413;
      port-forwarding-enabled = true;
      utp-enabled = false;
      umask = "002";

      rpc-enabled = true;
      rpc-bind-address = "0.0.0.0";
      rpc-port = 9091;
      rpc-url = "/transmission/";
      rpc-authentication-required = false;
      rpc-whitelist-enabled = false;
      rpc-host-whitelist-enabled = false;
    };
  };
  systemd.services.transmission.unitConfig.RequiresMountsFor = [
    "/downloads"
    "/watch"
  ];

  services.sonarr = {
    enable = true;
    user = "mishok13";
    group = "users";
  };
  systemd.services.sonarr.unitConfig.RequiresMountsFor = [ "/tv" ];

  services.radarr = {
    enable = true;
    user = "mishok13";
    group = "users";
  };
  systemd.services.radarr.unitConfig.RequiresMountsFor = [ "/movies" ];

  services.prowlarr.enable = true;
  services.flaresolverr.enable = true;

  services.samba = {
    enable = true;
    openFirewall = true;
    settings = {
      global = {
        workgroup = "WORKGROUP";
        "server role" = "standalone server";
        "log file" = "/var/log/samba/log.%m";
        "max log size" = 1000;
        "logging" = "file";
        "map to guest" = "bad user";
        "usershare allow guests" = "yes";
      };
      public = {
        browseable = "yes";
        comment = "Public samba share.";
        "guest ok" = "yes";
        path = "/mnt/media";
        "read only" = "yes";
      };
    };
  };
  services.samba-wsdd = {
    enable = true;
    openFirewall = true;
  };

  system.stateVersion = "26.05";
}
