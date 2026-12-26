{
  config,
  lib,
  pkgs,
  flake,
  ...
}:

{
  imports = [
    flake.nixosModules.common
    flake.nixosModules.syncthing
    flake.nixosModules.remote-builder
    flake.nixosModules.build-offload
    flake.nixosModules.nfs
    flake.nixosModules.caddy
    ./containers.nix
    ./hardware-configuration.nix
  ];
  networking.hostName = "beafiboi";
  networking.firewall.allowedTCPPorts = [ 9400 ];
  system.stateVersion = "25.05";

  services.gitlab-runner.services.default.registrationFlags = [ "--docker-devices /dev/kvm" ];

  caddy = {
    jellyfin = 8096;
    ollama = 11434;
  };

  boot.kernelPackages = lib.mkForce pkgs.linuxPackages_6_18;

  hardware.graphics.enable = true;
  services.xserver.videoDrivers = [ "nvidia" ];

  hardware.nvidia = {
    open = false;
    modesetting.enable = true;
    # Tesla P4 is not supported in newer versions ;(
    package = config.boot.kernelPackages.nvidiaPackages.mkDriver {
      version = "580.196.07";
      sha256_64bit = "sha256-CqsFGNtTz3PEEtx/MrvIUMqV6DnYkj0N5L/0LByRac4=";
      openSha256 = "sha256-vCC4RST8aILkEgmM9i29UEyLORLQ5eRvX2LgNypsO4U=";
      settingsSha256 = "sha256-j7ENxh4VYIirMJSVVs2ei+NQULW5an8s4VQEwhVAqhc=";
      persistencedSha256 = "sha256-s7nI5BlnUwwPVoDjdete6B2wjDcoVgDd0UK9aZBrk00=";
    };
  };
  hardware.nvidia-container-toolkit.enable = true;

  nixpkgs.config.allowUnfree = true;

  services.ollama = {
    enable = true;
    package = pkgs.ollama-cuda.override {
      cudaPackages = pkgs.cudaPackages_12;
      # Query with `nvidia-smi --query-gpu=compute_cap`
      cudaArches = [ "61" ];
    };
    loadModels = [
      "qwen2.5-coder:7b"
      "codellama:7b"
      "deepseek-coder-v2:16b"

      "llama3.2:3b"
      "mistral:7b"
      "qwen2.5:7b"
      "llama3.1:8b"

      "llama3.2:3b"
      "phi3:3.8b"
    ];
    openFirewall = false;
    host = "127.0.0.1";
  };
}
