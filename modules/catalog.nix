# The service catalog: ONE entry per service.
# Read by ingress.nix (nginx hosts, dashboard tiles) and tools.nix (Gatus checks).
# This is a plain attribute set, not a NixOS module.
# One entry per service. `port` = proxied by nginx as <name>.ethren.top
# (LAN/tunnel); entries without a port live on another host name.
# `health` is a keyless URL the dashboard pings to show the status dot.
{
  plex        = { group = "Media";     title = "Plex";        desc = "Media server"; icon = "plex";        url = "https://plex.ethren.eu";        health = "http://127.0.0.1:32400/identity"; };
  jellyfin    = { group = "Media";     title = "Jellyfin";    desc = "Media server";   icon = "jellyfin";    port = 8096; health = "http://127.0.0.1:8096/health";
                  nginx = "client_max_body_size 0; proxy_buffering off;"; };
  ersatztv    = { group = "Media";     title = "ErsatzTV";    desc = "Live TV channels"; icon = "ersatztv";  port = 8409; health = "http://127.0.0.1:8409/";
                  nginx = "client_max_body_size 0; proxy_buffering off; proxy_read_timeout 3600s;"; };
  radarr      = { group = "Media";     title = "Radarr";      desc = "Movies";       icon = "radarr";      port = 7878; health = "http://127.0.0.1:7878/radarr/ping"; };
  sonarr      = { group = "Media";     title = "Sonarr";      desc = "TV shows";     icon = "sonarr";      port = 8989; health = "http://127.0.0.1:8989/sonarr/ping"; };
  prowlarr    = { group = "Media";     title = "Prowlarr";    desc = "Indexers";     icon = "prowlarr";    port = 9696; health = "http://127.0.0.1:9696/prowlarr/ping"; };
  lidarr      = { group = "Media";     title = "Lidarr";      desc = "Music";        icon = "lidarr";      port = 8686; health = "http://127.0.0.1:8686/ping"; };
  qbittorrent = { group = "Downloads"; title = "qBittorrent"; desc = "Downloads";    icon = "qbittorrent"; port = 8080; health = "http://127.0.0.1:8080/";
                  widget = { type = "qbittorrent"; url = "http://127.0.0.1:8080"; }; };
  pinchflat   = { group = "Downloads"; title = "Pinchflat";   desc = "YouTube downloads"; icon = "pinchflat"; port = 8945; health = "http://127.0.0.1:8945/";
                  nginx = "client_max_body_size 0; proxy_buffering off;"; };
  yubal       = { group = "Downloads"; title = "Yubal";       desc = "YouTube Music"; icon = "mdi-youtube";  port = 8000; health = "http://127.0.0.1:8000/"; };
  docuseal    = { group = "Apps";      title = "DocuSeal";    desc = "Document signing"; icon = "docuseal";  port = 8102; health = "http://127.0.0.1:8102/";
                  nginx = "client_max_body_size 100m;"; };
  vaultwarden = { group = "Apps";      title = "Vaultwarden"; desc = "Passwords";    icon = "vaultwarden"; url = "https://vaultwarden.ethren.eu"; health = "http://127.0.0.1:8285/alive"; };
  nextcloud   = { group = "Apps";      title = "Nextcloud";   desc = "Files";        icon = "nextcloud";   url = "https://nextcloud.ethren.eu";   health = "http://127.0.0.1:6398/status.php"; };
  immich      = { group = "Apps";      title = "Immich";      desc = "Photos";        icon = "immich";      port = 2283; health = "http://127.0.0.1:2283/api/server/ping";
                  # large photo/video uploads: no buffering, no body size limit
                  nginx = "proxy_buffering off; proxy_request_buffering off; client_max_body_size 0;"; };
  searxng     = { group = "Tools";     title = "SearXNG";     desc = "Private search"; icon = "searxng";       port = 8888; health = "http://127.0.0.1:8888/healthz"; };
  files       = { group = "Apps";      title = "Files";       desc = "File browser";   icon = "filebrowser"; port = 8091; health = "http://127.0.0.1:8091/";
                  # uploads (if ever enabled) and archive downloads: no body limit, no buffering
                  nginx = "proxy_buffering off; proxy_request_buffering off; client_max_body_size 0;"; };
  changedetection = { group = "Tools"; title = "Change Detection"; desc = "Page watcher"; icon = "changedetection"; port = 5000; health = "http://127.0.0.1:5000/"; };
  status      = { group = "Tools";     title = "Status";      desc = "Uptime + alerts"; icon = "gatus";       port = 8093; health = "http://127.0.0.1:8093/health"; };
  # static site served straight by nginx (services.bentopdf), so no proxy port here
  bentopdf    = { group = "Tools";     title = "BentoPDF";    desc = "PDF tools";      icon = "mdi-file-pdf-box"; url = "https://pdf.ethren.top"; health = "https://pdf.ethren.top/"; };
  code        = { group = "Tools";     title = "VS Code";     desc = "Browser editor"; icon = "vscode";       port = 8100; health = "http://127.0.0.1:8100/version";
                  nginx = "proxy_buffering off; client_max_body_size 0; auth_basic \"VS Code\"; auth_basic_user_file /mnt/cache/lib/secrets/code.htpasswd;"; };
  paperless   = { group = "Apps";      title = "Paperless";   desc = "Documents";      icon = "paperless-ngx"; port = 28981; health = "http://127.0.0.1:28981/accounts/login/";
                  nginx = "client_max_body_size 0; proxy_read_timeout 300s;"; };
  scan        = { group = "Tools";     title = "Scanner";     desc = "Scan to Paperless"; icon = "mdi-scanner"; port = 8101; health = "http://127.0.0.1:8101/";
                  nginx = "client_max_body_size 0; proxy_read_timeout 300s; proxy_buffering off;"; };
  jump        = { group = "Tools";     title = "Jump box";    desc = "Browser inside the LAN"; icon = "firefox";  port = 3010; health = "http://127.0.0.1:3010/";
                  nginx = "proxy_buffering off; proxy_read_timeout 3600s; client_max_body_size 0; auth_basic \"Jump box\"; auth_basic_user_file /mnt/cache/lib/secrets/code.htpasswd;"; };
  cockpit     = { group = "Tools";     title = "Cockpit";     desc = "Server admin";   icon = "cockpit";     port = 9090; health = "http://127.0.0.1:9090/";
                  nginx = "proxy_buffering off;"; };
  # opens Cockpit on the nightly job: Start button + live log (asks for the felix password)
  nightly     = { group = "Tools";     title = "Nightly job";  desc = "Run now + log";   icon = "mdi-backup-restore"; url = "https://cockpit.ethren.top/system/services#/nightly-cache.service"; health = "http://127.0.0.1:9090/"; };
  # speed test: use it on the LAN (through Cloudflare it only measures the tunnel path)
  speedtest   = { group = "Tools";     title = "Speed Test";  desc = "LAN speed";     icon = "openspeedtest"; port = 3000; health = "http://127.0.0.1:3000/";
                  # accurate measurements: no buffering, large upload bodies
                  nginx = "proxy_buffering off; proxy_request_buffering off; client_max_body_size 0;"; };
}
