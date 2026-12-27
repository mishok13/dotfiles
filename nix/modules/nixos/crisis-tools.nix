{ pkgs, ... }:

{
  programs.bcc.enable = true;
  programs.iotop.enable = true;
  programs.tcpdump.enable = true;
  services.sysstat.enable = true;

  environment.systemPackages = [
    pkgs.bpftrace
    pkgs.cpuid
    pkgs.ethtool
    pkgs.lsof
    pkgs.msr-tools
    pkgs.nicstat
    pkgs.numactl
    pkgs.perf
    pkgs.strace
    pkgs.sysstat
    pkgs.trace-cmd
  ];
}
