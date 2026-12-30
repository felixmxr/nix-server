{ lib, ... }:

# Paperless-ngx: document archive with OCR (https://paperless.ethren.top, nginx host + tile
# come from catalog.nix).
#
# Storage layout:
#   /mnt/cache/lib/paperless          app data, search index, SQLite DB, consume folder
#                                     (NVMe, in the nightly backup, never evicted)
#   /mnt/storage/paperless/media      the document archive (originals + thumbnails): on the
#                                     pool, so it is parity-protected and does not fill the NVMe
#
# Scans can be dropped into the "paperless-consume" Samba share (fileshares.nix); Paperless
# picks them up and removes them from the folder.
#
# The admin password is NOT in this repo: it is read from a root-only file that has to exist
# before the first start (one line, only the password). The login name is "admin".
{
  services.paperless = {
    enable = true;
    address = "127.0.0.1";                                    # only nginx can reach it
    port = 28981;
    dataDir = "/mnt/cache/lib/paperless";
    mediaDir = "/mnt/storage/paperless/media";
    passwordFile = "/mnt/cache/lib/secrets/paperless-admin.pass";

    settings = {
      PAPERLESS_URL = "https://paperless.ethren.top";
      PAPERLESS_ALLOWED_HOSTS = "paperless.ethren.top,127.0.0.1,localhost";
      PAPERLESS_CSRF_TRUSTED_ORIGINS = "https://paperless.ethren.top";
      PAPERLESS_USE_X_FORWARD_HOST = true;
      PAPERLESS_PROXY_SSL_HEADER = ''["HTTP_X_FORWARDED_PROTO", "https"]'';
      PAPERLESS_TIME_ZONE = "Europe/Vienna";
      PAPERLESS_OCR_LANGUAGE = "deu+eng";
    };
  };

  systemd.services.paperless-web.unitConfig.RequiresMountsFor = [ "/mnt/storage/paperless/media" ];
}
