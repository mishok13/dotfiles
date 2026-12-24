{
  config,
  pkgs,
  ...
}:

let
  homeIgnores = builtins.concatStringsSep "\n" (
    [ "/*" ]
    ++ builtins.map (dir: "!/${dir}/") [
      "work"
      "nonwork"
      ".config"
    ]
  );
in
{
  programs = {
    ripgrep = {
      enable = true;
      arguments = [
        "--type-add=pypkg:{pyproject.toml,setup.py,setup.cfg,requirements.txt}"
        "--type-add=jenkins:{*.jenkinsfile,Jenkinsfile}"
        "--hidden"
        "--smart-case"
      ];
    };

    fd = {
      enable = true;
      hidden = true;
      ignores = [ ".git/" ];
    };

    parallel.enable = true;
  };

  home.packages = [
    pkgs.age
    pkgs.age-plugin-yubikey
    pkgs.apm-cli
    pkgs.bat
    pkgs.cabal-install
    pkgs.clang
    pkgs.eza
    pkgs.fish
    pkgs.fzf
    pkgs.harper
    pkgs.hcloud
    pkgs.hledger
    pkgs.htop
    pkgs.hyperfine
    pkgs.ispell
    pkgs.just
    pkgs.mise
    pkgs.nixfmt
    pkgs.nixos-rebuild
    pkgs.nodejs
    pkgs.nurl
    pkgs.nushell
    pkgs.pre-commit
    pkgs.prek
    pkgs.ripgrep
    pkgs.rustup
    pkgs.sops
    pkgs.starship
    pkgs.stow
    pkgs.tofu-ls
    pkgs.trufflehog
    pkgs.typst
    pkgs.typstyle
    pkgs.uiua
    pkgs.uv
    pkgs.watchexec
    pkgs.yubikey-manager
    pkgs.zola
  ];

  home.file = {
    ".rgignore".text = ".git/\n" + homeIgnores;
    ".fdignore".text = homeIgnores;
    ".local/bin/git-clean-merged" = {
      source = ../../scripts/git_clean_merged.py;
      executable = true;
    };
  };
}
