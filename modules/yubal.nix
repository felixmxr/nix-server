{ config, pkgs, ... }:

# Yubal (https://github.com/guillevc/yubal): downloads YouTube Music albums
# and playlists into the music library (Artist/Year - Album/NN - Title.ext).
# There is no NixOS module, so it runs as a container bound to localhost;
# nginx serves it as yubal.<domain> (see ingress.nix). It has no login of its
# own: keep it behind Cloudflare Access / the LAN. Do NOT add YouTube cookies.
#
# It runs as the same user as Lidarr (PUID) in the media group (PGID), so
# files and folders created by either tool can be changed by the other, and
# Plex can read them.
{
  virtualisation.oci-containers.containers.yubal = {
    image = "ghcr.io/guillevc/yubal:latest";
    autoStart = true;
    ports = [ "127.0.0.1:8000:8000" ];
    environment = {
      PUID = toString config.users.users.lidarr.uid;
      PGID = toString config.users.groups.media.gid;
      YUBAL_HOST = "0.0.0.0";            # reachable through the published port
      YUBAL_TZ = "Europe/Vienna";
      YUBAL_AUDIO_FORMAT = "m4a";        # AAC: plays everywhere, incl. Plex on Apple devices
    };
    volumes = [
      "/mnt/storage/media/files/music:/app/data"   # music library output
      "/mnt/cache/lib/yubal:/app/config"           # settings / state
    ];
  };

  systemd.services.podman-yubal = {
    # never start while /mnt/storage is not mounted (it would write into an empty folder)
    unitConfig.RequiresMountsFor = [ "/mnt/cache/lib" "/mnt/storage/media/files/music" ];
    serviceConfig.ExecStartPre = [ "+${pkgs.coreutils}/bin/install -d -o lidarr -g media -m 0750 /mnt/cache/lib/yubal" ];
  };
}
