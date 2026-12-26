{ pkgs, pname, ... }:

pkgs.writers.writePython3Bin pname { doCheck = false; } (builtins.readFile ./git_clean_merged.py)
