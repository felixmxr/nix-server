{ lib, ... }:

# ErsatzTV (https://ersatztv.org): turns the media library into virtual live-TV channels with
# schedules and a program guide, for Jellyfin / Plex / any IPTV app (https://ersatztv.ethren.top,
# nginx host + tile from catalog.nix). Streams are transcoded with FFmpeg only while somebody
# watches a channel; when idle it only keeps its schedules up to date and scans the libraries.
#
# For Jellyfin (same host): add a "Live TV" tuner of type M3U with
#   http://127.0.0.1:8409/iptv/channels.m3u   and the guide  http://127.0.0.1:8409/iptv/xmltv.xml
#
#   /mnt/cache/lib/ersatztv   config and database (cache tier, in the nightly backup)
#   /var/cache/ersatztv       transcode temp files
#
# It runs in the media group, so it reads /mnt/storage/media/files like Plex and Jellyfin. The
# module runs it as a DynamicUser; that is turned off here so the state can live on /mnt/cache/lib
# (same approach as Gatus). No login of its own: LAN and Cloudflare Access only. Hardware
# transcoding (VAAPI, /dev/dri/renderD128) is picked in the ErsatzTV settings (FFmpeg profile).
{
  services.ersatztv = {
    enable = true;
    group = "media";                                   # pinned gid in arr.nix
    environment = {
      ETV_CONFIG_FOLDER = "/mnt/cache/lib/ersatztv/config";
      ETV_TRANSCODE_FOLDER = "/var/cache/ersatztv";
    };
  };

  users.users.ersatztv.extraGroups = [ "render" "video" ];
  systemd.tmpfiles.rules = [ "d /mnt/cache/lib/ersatztv 0750 ersatztv media -" ];

  systemd.services.ersatztv = {
    unitConfig.RequiresMountsFor = [ "/mnt/cache/lib" "/mnt/storage/media/files" ];
    serviceConfig = {
      DynamicUser = lib.mkForce false;
      StateDirectory = lib.mkForce null;
      CacheDirectory = "ersatztv";
      WorkingDirectory = lib.mkForce "/mnt/cache/lib/ersatztv";
    };
  };
}
