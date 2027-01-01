{ config, ... }:

# Jump box: a Firefox that runs INSIDE the home network and is streamed to your browser
# (https://jump.ethren.top, nginx host + tile from catalog.nix), to open LAN-only web pages
# (router, printer, Home Assistant, cameras, ...) when you are away and cannot install Tailscale.
# linuxserver.io's Firefox image (KasmVNC): streams over plain HTTP/WebSocket, so it works
# through the Cloudflare tunnel.
#
# SECURITY: whoever gets in can browse everything on the LAN. It is protected by nginx basic
# auth (same login as VS Code, /mnt/cache/lib/secrets/code.htpasswd) plus Cloudflare Access from
# outside; the container itself only listens on 127.0.0.1. Do not remove either.
#
#   /mnt/cache/lib/firefox   the browser profile (bookmarks, logins), in the nightly backup
{
  users.users.jumpbox = { isSystemUser = true; group = "jumpbox"; uid = 3000; };
  users.groups.jumpbox = { gid = 3000; };

  virtualisation.oci-containers.containers.jumpbox = {
    image = "lscr.io/linuxserver/firefox:latest";
    autoStart = true;
    ports = [ "127.0.0.1:3010:3000" ];
    environment = {
      PUID = toString config.users.users.jumpbox.uid;
      PGID = toString config.users.groups.jumpbox.gid;
      TZ = "Europe/Vienna";
      TITLE = "Jump box";
    };
    volumes = [ "/mnt/cache/lib/firefox:/config" ];
    extraOptions = [
      "--shm-size=1g"          # Firefox crashes with the default 64 MB
      "--memory=1500m"         # the server has little spare RAM: cap the browser
    ];
  };

  systemd.tmpfiles.rules = [ "d /mnt/cache/lib/firefox 0750 jumpbox jumpbox -" ];
  systemd.services.podman-jumpbox.unitConfig.RequiresMountsFor = [ "/mnt/cache/lib" ];
}
