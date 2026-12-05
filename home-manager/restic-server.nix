{ lib, pkgs, ... }:

{
  systemd.user.services.restic-rest-server = {
    Unit.Description = "restic REST server for bigboi backups";
    Service = {
      ExecStart = "${lib.getExe pkgs.restic-rest-server} --listen 100.99.75.13:8000 --path %h/backups/restic --private-repos";
      Restart = "on-failure";
      RestartSec = 30;
    };
    Install.WantedBy = [ "default.target" ];
  };
}
