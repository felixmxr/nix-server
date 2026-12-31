{ ... }:

# Jellyfin (https://jellyfin.org): second media server next to Plex, same libraries
# (https://jellyfin.ethren.top, nginx host + tile from catalog.nix). Jellyfin has its own
# user logins; the first start shows a setup wizard in the browser.
#
#   /mnt/cache/lib/jellyfin   config, database, metadata (cache tier, in the nightly backup)
#   /var/cache/jellyfin       transcode and image cache (can be recreated, module default)
#
# It runs in the media group, so it reads /mnt/storage/media/files like Plex does. Add the
# libraries in the wizard (movies, series, music, youtube). Hardware transcoding uses the
# Intel iGPU through VAAPI (the graphics driver is set up in plex.nix); the module writes
# that setting to encoding.xml on the first start only (later changes are made in the dashboard).
{
  services.jellyfin = {
    enable = true;
    group = "media";                                   # pinned gid in arr.nix
    dataDir = "/mnt/cache/lib/jellyfin";
    hardwareAcceleration = {
      enable = true;
      type = "vaapi";
      device = "/dev/dri/renderD128";
    };
  };

  users.users.jellyfin.extraGroups = [ "render" "video" ];

  systemd.services.jellyfin.unitConfig.RequiresMountsFor = [ "/mnt/storage/media/files" ];
}
