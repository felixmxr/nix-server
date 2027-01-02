{ pkgs, lib, inputs, ... }:

let
  stoppedServices = [
    # media, apps, databases, file shares
    "radarr.service" "sonarr.service" "qbittorrent.service" "prowlarr.service"
    "vaultwarden.service" "plex.service" "phpfpm-nextcloud.service" "postgresql.service"
    "immich-server.service" "lidarr.service" "podman-yubal.service" "pinchflat.service"
    "jellyfin.service" "ersatztv.service" "samba-smbd.service"
    # Nextcloud's background job (every 5 minutes); a run already in progress is stopped below
    "nextcloud-cron.timer"
    # paperless
    "paperless-web.service" "paperless-consumer.service" "paperless-scheduler.service"
    "paperless-task-queue.service"
    # tools (their data in /mnt/cache/lib is copied while they are stopped)
    "podman-jumpbox.service" "docuseal.service" "changedetection-io.service"
    "openvscode-server.service" "filebrowser-quantum.service" "gatus.service"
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
    export PATH=${lib.makeBinPath [ pkgs.rsync pkgs.findutils pkgs.coreutils pkgs.gawk pkgs.gnugrep pkgs.gnused pkgs.bc pkgs.util-linux ]}:$PATH
    ${builtins.readFile ./cacher.sh}
  '';

  # The services are stopped for the cache-tier move only. SnapRAID runs after it, so parity
  # reflects the post-move state; snapraid-btrfs syncs from btrfs snapshots, so a bad sync can
  # be rolled back and the services do not have to wait for it.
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
    ${pkgs.systemd}/bin/systemctl stop nextcloud-cron.service
    # 6th argument = FORCECACHE: stays on the cache, never refilled, never evicted (service state,
    #   Immich thumbnails and encoded videos)
    # 7th argument = NOCACHE: stays off the cache, never refilled, and evicted if it lands
    #   there (new uploads go to the cache first; they were copied to the pool before) -
    #   Immich's original photos and videos, Time Machine, the btrfs snapshots (.snapshots)
    # 8th argument = how many percent of the NVMe the cached files may use
    # 9th argument = mirrored directory: its pool copy is kept identical, deletions included
    ${cacherScript}/bin/cacher /mnt/storage /mnt/cache /mnt/pool 7 100M \
      "(lib|container|immich/thumbs|immich/encoded-video)" \
      "(immich|timemachine|\.snapshots)" \
      50 lib
    result=$?
    status=0
    if [ $result -eq 2 ]; then
      echo "ERROR: cacher did not run, skipping the SnapRAID sync as well"
      exit 2
    elif [ $result -ne 0 ]; then
      status=1
    fi
    # touch sets missing sub-second timestamps on the live files, so it runs while all is quiet
    snapraid touch || { echo "ERROR: snapraid touch failed"; status=1; }
    # The sync itself reads read-only btrfs snapshots, so the services can run again already
    echo "[$(date '+%T')] Starting services:$running"
    restore || { echo "ERROR: not all services could be started"; status=1; }
    running=""
    echo "[$(date '+%T')] Starting SnapRAID sync"
    snapraid-btrfs -C number sync || { echo "ERROR: SnapRAID sync failed"; status=1; }
    echo "[$(date '+%T')] nightly-cache finished"
    exit $status   # not 0 = systemd marks the job as failed and notify-failure sends the alert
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
    # all drives have to be mounted (also the single disks behind the /mnt/pool mergerfs)
    unitConfig.RequiresMountsFor = [
      "/mnt/cache" "/mnt/pool" "/mnt/storage" "/mnt/data/data1" "/mnt/data/data2"
      "/mnt/content/data1" "/mnt/content/data2" "/mnt/parity/parity1"
    ];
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
