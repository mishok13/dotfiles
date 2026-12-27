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

    bat.enable = true;
    eza.enable = true;
    fzf = {
      enable = true;
      enableFishIntegration = false;
      historyWidget.command = "";
    };
    uv.enable = true;
    parallel.enable = true;
    htop.enable = true;
  };

  home.packages = [ pkgs.just ];

  home.file = {
    ".rgignore".text = ".git/\n" + homeIgnores;
    ".fdignore".text = homeIgnores;
  };
}
