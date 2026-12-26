{ pkgs, pname, ... }:

(pkgs.writers.writePython3Bin pname { doCheck = false; } (
  builtins.readFile ./tailscale_prometheus_sd.py
)).overrideAttrs
  (old: {
    meta = old.meta // {
      platforms = pkgs.lib.platforms.linux;
    };
  })
