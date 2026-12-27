{
  description = "NixOS + home manager config";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.05";

    # Dedicated nixpkgs pin for caddy so its FOD vendor hash only churns when this
    # input is bumped, not on weekly lockfile maintenance. Kept as a fixed commit on
    # purpose: `nix flake update` cannot move a commit-pinned input, so weekly
    # maintenance leaves caddy untouched. Renovate bumps this commit monthly via the
    # `nixpkgs-caddy` customManager in renovate.json; the caddy-hash workflow then
    # syncs flake.lock and fixes the vendor hash.
    nixpkgs-caddy.url = "github:nixos/nixpkgs/4df1b885d76a54e1aa1a318f8d16fd6005b6401f";

    blueprint = {
      url = "github:numtide/blueprint";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixgl = {
      url = "github:nix-community/nixGL";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs-stable";
    };
  };

  outputs =
    inputs:
    inputs.blueprint {
      inherit inputs;
      prefix = "nix";
      nixpkgs = {
        overlays = [
          (
            _final: prev:
            let
              stable = inputs.nixpkgs-stable.legacyPackages.${prev.stdenv.hostPlatform.system};
            in
            {
              inherit (stable) emacs emacsPackagesFor azure-cli;
            }
          )
        ];
        config.allowUnfreePredicate =
          pkg:
          let
            lib = inputs.nixpkgs.lib;
            nvidiaLicenses = lib.attrValues (lib.filterAttrs (n: _: lib.hasPrefix "nvidia" n) lib.licenses);
          in
          builtins.elem (lib.getName pkg) [
            "copilot-language-server"
            "helvetica-neue-lt-std"
            "nvidia-kernel-modules"
            "nvidia-settings"
            "nvidia-x11"
          ]
          || lib.all (l: builtins.elem l nvidiaLicenses) (lib.toList (pkg.meta.license or [ ]));
      };
      systems = [
        "x86_64-linux"
        "aarch64-darwin"
      ];
    };
}
