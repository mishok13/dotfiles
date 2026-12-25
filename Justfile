export NIX_CONFIG := "access-tokens = github.com=" + `gh auth token`

test-renovate:
    nix run nixpkgs#renovate -- --platform=local --repository-cache=reset

apply profile=`hostname`:
    home-manager switch --flake .#{{profile}}

build profile=`hostname`:
    home-manager build --flake .#{{profile}}

cache-push:
    #!/usr/bin/env sh
    set -eu
    gen=$(readlink -f ~/.local/state/nix/profiles/home-manager)
    nix copy -s --no-check-sigs --to ssh-ng://bigboi "$gen"
    ssh bigboi "mkdir -p gcroots && nix-store --realise $gen --add-root gcroots/$(hostname)-home"

update input="":
    nix flake update {{input}}

nixos-build config host=config:
    nix run 'nixpkgs#nixos-rebuild' -- build --flake '.#{{ config }}' --target-host {{ host }} --sudo --build-host {{ host }}

nixos-switch config host=config:
    nix run 'nixpkgs#nixos-rebuild' -- switch --flake '.#{{ config }}' --target-host {{ host }} --sudo --build-host {{ host }}

nixos-boot config host=config:
    nix run 'nixpkgs#nixos-rebuild' -- boot --flake '.#{{ config }}' --target-host {{ host }} --sudo --build-host {{ host }}

secrets:
    #!/usr/bin/env bash
    set -euo pipefail
    op inject -i nixos/secrets/secrets.tpl.yaml \
      | sops encrypt --filename-override nixos/secrets/secrets.yaml > nixos/secrets/secrets.yaml.new
    mv nixos/secrets/secrets.yaml.new nixos/secrets/secrets.yaml
    for host in tiniboi beafiboi; do
      for part in key cert; do
        f="nixos/secrets/syncthing-$host-$part.pem"
        op read "op://WebServer/Syncthing $host $part/notesPlain" \
          | sops encrypt --filename-override "$f" > "$f.new"
        mv "$f.new" "$f"
      done
    done
    for host in tiniboi bigboi; do
      f="nixos/secrets/restic-offsite-$host-ssh-key.pem"
      op read "op://WebServer/Restic offsite $host SSH/private key?ssh-format=openssh" \
        | sops encrypt --filename-override "$f" > "$f.new"
      mv "$f.new" "$f"
    done

docker-services:
    rsync -avz orchestration/playbooks/templates/compose-orangepi.yaml orangepi:~/.config/compose.yaml
    ssh orangepi "cd ~/.config && docker compose up -d --remove-orphans --pull always"
