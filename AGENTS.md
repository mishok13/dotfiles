# NixOS Dotfiles Repository

## Repository Structure

The flake uses [blueprint](https://numtide.github.io/blueprint/main/getting-started/folder_structure/)
with `prefix = "nix"`: outputs are derived from the folder layout under `nix/`, `flake.nix` only lists inputs.

- `nix/hosts/<host>/configuration.nix` — NixOS host (output `nixosConfigurations.<host>`)
- `nix/hosts/<host>/hardware-configuration.nix` and other host-only files sit next to it
- `nix/hosts/<host>/users/<user>.nix` — Home Manager config for that user on that host. On NixOS hosts it is
  wired in automatically; on hosts without `configuration.nix` it is a standalone config named `<user>@<host>`
- `nix/modules/nixos/<name>` — reusable NixOS modules, imported as `flake.nixosModules.<name>`
  (`common` pulls in sops-nix, `user`, `offsite-backup` and `crisis-tools`; `monitoring` is prometheus +
  grafana + alertmanager + tailscale-exporter)
- `nix/modules/home/<name>` — reusable Home Manager modules, imported as `flake.homeModules.<name>`
  (`linux-desktop`, `macos`, `server` are the per-kind profiles)
- `nix/packages/<name>` — own packages (`perSystem.self.<name>` inside modules)
- `nix/checks/<name>.nix` — flake checks
- `nix/devshell.nix` — `nix develop` shell with just, nixfmt, prek, prettier, sops
- `nix/lib/default.nix` — shared data (`flake.lib.syncthingDevices`)
- `flake.nix` sets the nixpkgs overlay (stable emacs, azure-cli) and the unfree allow list for every host and user
- Module arguments available everywhere: `inputs`, `flake`, `perSystem` (e.g. `perSystem.llm-agents.pi`)
- `secrets/` — SOPS-encrypted secrets, generated from 1Password via `just secrets`
- `pi/` — agent instructions, skills and pi extensions (linked into `~` by `nix/modules/home/llm.nix`)
- `orchestration/` — Ansible playbooks and Docker Compose templates (legacy, being migrated to NixOS)
- `nix.custom.conf` — `/etc/nix/nix.custom.conf` for non-NixOS machines (homelab cache, bigboi builder), installed by `bootstrap.sh`
- `Justfile` — Task runner commands

## Building and Deploying

### Home Manager (user environment)

```
just build [host] [user]   # Build <user>@<host> home-manager config (default: current hostname and $USER)
just apply [host] [user]   # Apply <user>@<host> home-manager config
```

### NixOS (system configuration)

```
just nixos-build <host>   # Build NixOS config on remote host
just nixos-switch <host>  # Build and apply NixOS config on remote host
```

These commands SSH into the target host, build remotely, and apply with sudo.
The `<host>` must be resolvable via SSH (either DNS, Tailscale, or SSH config).

### Docker Services (legacy, prefer NixOS systemd services)

```
just docker-services  # Deploy orangepi compose file via rsync+ssh
```

## NixOS Host Conventions

- Each host has `nix/hosts/<host>/configuration.nix` and `nix/hosts/<host>/hardware-configuration.nix`
- Docker Compose stacks are embedded in nix config via `pkgs.writeText` and managed as systemd oneshot services
- Secrets use SOPS with age keys (`sops.secrets.*` in nix, `.sops.yaml` for key config)
- All hosts import `flake.nixosModules.common` (docker, tailscale, openssh, gitlab-runner, prometheus node exporter)

## Current Hosts

- **bigboi** — NixOS media server (immich, transmission, sonarr, radarr, prowlarr, NFS, Samba)
- **beafiboi** — NixOS (nvidia/CUDA, ollama, jellyfin, syncthing, NFS client)
- **tiniboi** — NixOS (caddy, grafana, prometheus, alertmanager, syncthing, NFS client)
- **orangepi** — Orange Pi 5 Plus, Ubuntu 22.04 (home assistant, omada controller, tailscale exit node; managed via Ansible/compose)

## Known Issues

- `/etc/localtime` on NixOS is a symlink — do not bind-mount it into Docker containers; use `TZ` env var instead

## Workflow

- Use `just` for all build/deploy commands, not raw nix/nixos-rebuild
- Run `just nixos-build <host>` to verify changes before `just nixos-switch <host>`
- NixOS switch exits non-zero if any service fails (including tailscale) — check actual service status via `ssh <host> systemctl status <service>`
