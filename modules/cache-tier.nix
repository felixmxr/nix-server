{ pkgs, lib, inputs, ... }:

let
  stoppedServices = [
    # media, apps, databases, file shares
    "radarr.service" "sonarr.service" "qbittorrent.service" "prowlarr.service"
    "vaultwarden.service" "plex.service" "phpfpm-nextcloud.service" "postgresql.service"
    "immich-server.service" "lidarr.service" "podman-yubal.service" "pinchflat.service"
    "jellyfin.service" "ersatztv.service" "samba-smbd.service"
    # paperless
    "paperless-web.service" "paperless-consumer.service" "paperless-scheduler.service"
    "paperless-task-queue.service"
    # tools (their data in /mnt/cache/lib is copied while they are stopped)
    "podman-jumpbox.service" "docuseal.service" "changedetection-io.service"
    "openvscode-server.service"
  ];

  snapraidBtrfs = pkgs.writeShellApplication {
    name = "snapraid-btrfs";

    runtimeInputs = with pkgs; [
      snapraid
      snapper
      bash
      gawk
      gnused
      gnugrep
      coreutils
    ];

    text = builtins.readFile "${inputs.snapraid-btrfs}/snapraid-btrfs";
  };

  cacherScript = pkgs.writeShellScriptBin "cacher" ''
    export PATH=${lib.makeBinPath [ pkgs.rsync pkgs.findutils pkgs.coreutils pkgs.gawk pkgs.gnugrep pkgs.gnused pkgs.bc ]}:$PATH
    ${builtins.readFile ./cacher.sh}
  '';

  # Services are stopped for the cache-tier move anyway, so this is also the
  # best moment to resync SnapRAID parity: the filesystem is quiesced, and
  # snapraid-btrfs takes a btrfs snapshot before/after the sync so a bad sync
  # can be rolled back. Runs after cacher so parity reflects the post-move
  # state instead of going stale until the next night's run.
  nightlyCacheScript = pkgs.writeShellScriptBin "nightly-cache" ''
    export PATH=${lib.makeBinPath [ pkgs.snapraid snapraidBtrfs ]}:$PATH
    # Only services that are running now are stopped and started again afterwards, so a
    # service that was switched off by hand (e.g. from the dashboard) stays off.
    running=""
    for s in ${lib.concatStringsSep " " stoppedServices}; do
      if ${pkgs.systemd}/bin/systemctl is-active --quiet "$s"; then running="$running $s"; fi
    done
    restore() { if [ -n "$running" ]; then ${pkgs.systemd}/bin/systemctl start $running; fi; }
    trap restore EXIT
    echo "[$(date '+%T')] Stopping services:$running"
    if [ -n "$running" ]; then ${pkgs.systemd}/bin/systemctl stop $running; fi
    ${cacherScript}/bin/cacher /mnt/storage /mnt/cache /mnt/pool 7 100M "(lib|container|\.snapshots|immich/thumbs|immich/encoded-video|timemachine)"
    echo "[$(date '+%T')] Starting SnapRAID touch + sync"
    snapraid touch
    snapraid-btrfs -C number sync
    echo "[$(date '+%T')] nightly-cache finished"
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
    description = "Move cold media from the cache tier back to the slow pool, then resync SnapRAID parity";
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
