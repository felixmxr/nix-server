{ pkgs, lib, ... }:

let
  stoppedServices = [ "radarr.service" "sonarr.service" "qbittorrent.service" "prowlarr.service" "vaultwarden.service" "plex.service" ];

  cacherScript = pkgs.writeShellScriptBin "cacher" ''
    export PATH=${lib.makeBinPath [ pkgs.rsync pkgs.findutils pkgs.coreutils pkgs.gawk pkgs.gnugrep pkgs.gnused pkgs.bc ]}:$PATH
    ${builtins.readFile ./cacher.sh}
  '';

  nightlyCacheScript = pkgs.writeShellScriptBin "nightly-cache" ''
    trap '${pkgs.systemd}/bin/systemctl start ${lib.concatStringsSep " " stoppedServices}' EXIT
    ${pkgs.systemd}/bin/systemctl stop ${lib.concatStringsSep " " stoppedServices}
    ${cacherScript}/bin/cacher /mnt/storage /mnt/cache /mnt/pool 7 100M "(lib|timemachine|\.snapshots)"
  '';

  notifyFailureScript = pkgs.writeShellScriptBin "notify-failure" ''
    unit="$1"
    {
      echo "Subject: nix-server: $unit failed"
      echo
      ${pkgs.systemd}/bin/systemctl status --no-pager "$unit"
    } | ${pkgs.msmtp}/bin/msmtp felix@ethren.eu
  '';
in
{
  environment.systemPackages = [ cacherScript ];

  systemd.services.nightly-cache = {
    description = "Move cold media from the cache tier back to the slow pool";
    unitConfig.OnFailure = "notify-failure@%n.service";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${nightlyCacheScript}/bin/nightly-cache";
    };
  };

  systemd.timers.nightly-cache = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "03:00";
      Persistent = true;
    };
  };

  systemd.services."notify-failure@" = {
    description = "Email notification for failed unit %i";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${notifyFailureScript}/bin/notify-failure %i";
    };
  };
}
