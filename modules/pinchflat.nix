{ pkgs, ... }:

# Pinchflat-NGX (https://github.com/TheBadFella/Pinchflat-NGX): downloads YouTube channels and
# playlists with yt-dlp into a media folder (https://pinchflat.ethren.top, nginx host + tile
# from catalog.nix). The plain "pinchflat" package in nixpkgs is marked insecure (CVEs in its
# dependencies), this maintained fork is the one nixpkgs recommends. It has no NixOS module,
# so the service is defined here (same settings the old module used).
#
#   /mnt/storage/media/files/youtube   downloaded videos (group media, so Plex can read them)
#   /mnt/cache/lib/pinchflat           its database and settings (cache tier, in the nightly backup)
#
# It has no login of its own ("selfhosted" mode, weak built-in secret): LAN and Cloudflare
# Access only. Do NOT add YouTube cookies.
let
  package = pkgs.pinchflat-ngx;
  stateDir = "/mnt/cache/lib/pinchflat";
  mediaDir = "/mnt/storage/media/files/youtube";
in
{
  users.users.pinchflat = {
    isSystemUser = true;
    group = "media";                                   # pinned gid in arr.nix
  };

  systemd.tmpfiles.rules = [ "d /mnt/cache/lib/pinchflat 0750 pinchflat media -" ];

  systemd.services.pinchflat = {
    description = "Pinchflat-NGX";
    after = [ "network.target" ];
    wantedBy = [ "multi-user.target" ];
    unitConfig.RequiresMountsFor = [ stateDir mediaDir ];
    environment = {
      PORT = "8945";
      MEDIA_PATH = mediaDir;
      CONFIG_PATH = stateDir;
      DATABASE_PATH = "${stateDir}/db/pinchflat.db";
      LOG_PATH = "${stateDir}/logs/pinchflat.log";
      METADATA_PATH = "${stateDir}/metadata";
      EXTRAS_PATH = "${stateDir}/extras";
      TMPFILE_PATH = "${stateDir}/tmp";
      TZ_DATA_PATH = "${stateDir}/extras/elixir_tz_data";
      LOG_LEVEL = "info";
      PHX_SERVER = "true";
      RUN_CONTEXT = "selfhosted";
      TZ = "Europe/Vienna";
    };
    serviceConfig = {
      Type = "simple";
      User = "pinchflat";
      Group = "media";
      ExecStartPre = "${package}/bin/migrate";
      ExecStart = "${package}/bin/pinchflat start";
      Restart = "on-failure";
      TimeoutStartSec = "600s";              # time for the database migrations
    };
  };
}
