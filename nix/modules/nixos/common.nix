{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

{
  imports = [
    inputs.sops-nix.nixosModules.sops
    ./user.nix
    ./offsite-backup.nix
  ];

  home-manager.useGlobalPkgs = false;

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.systemd-boot.configurationLimit = 10;

  boot.kernelPackages = pkgs.linuxPackages_latest;

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  nix.settings.auto-optimise-store = true;

  # Harmonia@bigboi caching
  nix.settings.substituters = [
    "https://nix-cache.mishok13.me"
    "https://cache.nixos.org"
  ];
  nix.settings.trusted-public-keys = [
    "cache.bigboi-1:s/pHwN4PlQy9Nk48gjV4qQEeiT/bm9UY8XPwi7U2BhY="
    "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
  ];

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 60d";
  };

  networking.firewall = {
    enable = true;
    # Kept loose as a precaution. It was originally required for Tailscale exit-node use
    # (https://github.com/tailscale/tailscale/issues/4432); these servers no longer use an
    # exit node (see services.tailscale below / dns-tier2-plan.md Phase 0.5), so strict
    # would likely also work, but loose is harmless and avoids surprises.
    checkReversePath = "loose";
    # The ports open here are likely excessive and should be trimmed to the minimum required
    allowedTCPPorts = [
      80
      443
      3478
    ];
    allowedUDPPorts = [
      41641
      3478
    ];
  };

  environment.systemPackages = with pkgs; [
    vim
    htop
    unixtools.netstat
    dig
  ];

  # Install terminfo for all terminal emulators so SSH sessions from any client
  # (kitty, alacritty, wezterm, etc.) get a matching terminfo entry.
  environment.enableAllTerminfo = true;

  services.openssh.enable = true;

  services.tailscale = {
    enable = true;
    authKeyFile = config.sops.secrets.tailscaleAuthKey.path;
    # These servers are physically on the LAN and never roam, so they must NOT route their
    # own 192.168.0.0/24 through tailscale. Accepting orangepi's advertised subnet route
    # and/or using it as an exit node pushed the whole LAN subnet into tailscale's route
    # table 52 (consulted before the main table), which broke all direct LAN reachability
    # to these hosts — tailscale became the only path in. See dns-tier2-plan.md Phase 0.5.
    #
    # We keep --accept-dns (MagicDNS) but drop --accept-routes. Exit-node USE is a per-client
    # choice; orangepi still OFFERS the exit node, so roaming clients (e.g. trakehner) can
    # still use it. These flags are cleared via `tailscale set` (the tailscaled-set unit runs
    # on every activation) so already-running nodes converge without needing a re-auth
    # (tailscaled-autoconnect only runs `tailscale up` when logged out).
    extraUpFlags = [
      "--accept-dns"
    ];
    extraSetFlags = [
      "--accept-routes=false"
      "--exit-node="
    ];
  };

  systemd.services.tailscaled.serviceConfig.RestartSec = "5s";
  systemd.services.tailscaled.stopIfChanged = false;

  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  sops.defaultSopsFile = ../../../secrets/secrets.yaml;
  sops.secrets.tailscaleAuthKey = { };
  sops.secrets."gitlabRunner/${config.networking.hostName}/token" = { };

  sops.templates."gitlab-runner-auth".content = ''
    CI_SERVER_URL=https://gitlab.com
    CI_SERVER_TOKEN=${config.sops.placeholder."gitlabRunner/${config.networking.hostName}/token"}
  '';

  services.prometheus.exporters.node = {
    enable = true;
    openFirewall = true;
    enabledCollectors = [
      "systemd"
      "textfile"
    ];
    extraFlags = [ "--collector.textfile.directory=/var/lib/prometheus-node-exporter-text" ];
  };

  systemd.tmpfiles.rules = [ "d /var/lib/prometheus-node-exporter-text 0755 root root -" ];

  virtualisation.docker = {
    enable = true;
    autoPrune = {
      enable = true;
      dates = "daily";
      flags = [
        "--all"
        "--filter"
        "until=72h"
      ];
    };
  };

  services.journald.settings.Journal.SystemMaxUse = "1G";

  services.gitlab-runner = {
    enable = true;
    settings = {
      concurrent = 4;
    };
    clear-docker-cache = {
      enable = true;
      dates = "Mon 03:00";
    };
    services = {
      default = {
        authenticationTokenConfigFile = config.sops.templates."gitlab-runner-auth".path;
        dockerImage = "debian:testing";
        requestConcurrency = 2;
        limit = 4;
        description = config.networking.hostName;
        registrationFlags = [
          "--env ${lib.escapeShellArg ''
            NIX_CONFIG=extra-substituters = https://nix-cache.mishok13.me
            extra-trusted-public-keys = cache.bigboi-1:s/pHwN4PlQy9Nk48gjV4qQEeiT/bm9UY8XPwi7U2BhY=''}"
        ];
      };
    };
  };

  # Required for uv-managed Python to work
  programs.nix-ld.enable = true;
}
