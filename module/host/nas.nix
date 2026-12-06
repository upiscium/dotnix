# NFS mount of the home NAS (10.12.1.5) at /mnt/nas.
#
# Mounted lazily through systemd automount so that boot never waits on the NAS
# and an unreachable NAS only fails the first access, not the system.
{ lib, pkgs, ... }:
let
  nasHost = "10.12.1.5";
  # /srv/nas on the NAS is the NFSv4 pseudo-root (fsid=0), exported rw to 10.12.0.0/16.
  nasExport = "/";
  mountPoint = "/mnt/nas";
in
{
  boot.supportedFilesystems = [ "nfs" ];
  environment.systemPackages = [ pkgs.nfs-utils ];

  fileSystems.${mountPoint} = {
    device = "${nasHost}:${nasExport}";
    fsType = "nfs";
    options = [
      "nfsvers=4.1" # the NAS enables only NFSv4.1 (4.2 is disabled)
      "_netdev"
      "nofail"
      "noatime"
      "x-systemd.automount"
      "noauto"
      "x-systemd.idle-timeout=600"
      "x-systemd.mount-timeout=15s"
    ];
  };
}
