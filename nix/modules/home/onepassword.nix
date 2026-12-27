{ pkgs, ... }:

{
  home.file.".config/1Password/ssh/agent.toml".source =
    (pkgs.formats.toml { }).generate "agent.toml"
      {
        ssh-keys = [
          {
            item = "GitHub";
            vault = "Personal";
          }
          {
            item = "GitHub Shell";
            vault = "Shell";
          }
          {
            item = "GitLab";
            vault = "Personal";
          }
        ];
      };

  programs.ssh.settings."*".IdentityAgent = "~/.1password/agent.sock";

  programs.git.settings."gpg \"ssh\"".program =
    if pkgs.stdenv.hostPlatform.isDarwin then
      "/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
    else
      "/opt/1Password/op-ssh-sign";
}
