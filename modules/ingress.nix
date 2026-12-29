{ pkgs, lib, ... }:

let
  domain = "ethren.top";

  # One entry per service. `port` = proxied by nginx as <name>.ethren.top
  # (LAN/tunnel); entries without a port live on another host name.
  # `health` is a keyless URL the dashboard pings to show the status dot.
  catalog = {
    plex        = { group = "Media";     title = "Plex";        desc = "Media server"; icon = "plex";        url = "https://plex.ethren.eu";        health = "http://127.0.0.1:32400/identity"; };
    radarr      = { group = "Media";     title = "Radarr";      desc = "Movies";       icon = "radarr";      port = 7878; health = "http://127.0.0.1:7878/radarr/ping"; };
    sonarr      = { group = "Media";     title = "Sonarr";      desc = "TV shows";     icon = "sonarr";      port = 8989; health = "http://127.0.0.1:8989/sonarr/ping"; };
    prowlarr    = { group = "Media";     title = "Prowlarr";    desc = "Indexers";     icon = "prowlarr";    port = 9696; health = "http://127.0.0.1:9696/prowlarr/ping"; };
    lidarr      = { group = "Media";     title = "Lidarr";      desc = "Music";        icon = "lidarr";      port = 8686; health = "http://127.0.0.1:8686/ping"; };
    qbittorrent = { group = "Downloads"; title = "qBittorrent"; desc = "Downloads";    icon = "qbittorrent"; port = 8080; health = "http://127.0.0.1:8080/";
                    widget = { type = "qbittorrent"; url = "http://127.0.0.1:8080"; }; };
    yubal       = { group = "Downloads"; title = "Yubal";       desc = "YouTube Music"; icon = "mdi-youtube";  port = 8000; health = "http://127.0.0.1:8000/"; };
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
    cockpit     = { group = "Tools";     title = "Cockpit";     desc = "Server admin";   icon = "cockpit";     port = 9090; health = "http://127.0.0.1:9090/";
                    nginx = "proxy_buffering off;"; };
    # opens Cockpit on the nightly job: Start button + live log (asks for the felix password)
    nightly     = { group = "Tools";     title = "Nightly job";  desc = "Run now + log";   icon = "mdi-backup-restore"; url = "https://cockpit.ethren.top/system/services#/nightly-cache.service"; health = "http://127.0.0.1:9090/"; };
    # speed test: use it on the LAN (through Cloudflare it only measures the tunnel path)
    speedtest   = { group = "Tools";     title = "Speed Test";  desc = "LAN speed";     icon = "openspeedtest"; port = 3000; health = "http://127.0.0.1:3000/";
                    # accurate measurements: no buffering, large upload bodies
                    nginx = "proxy_buffering off; proxy_request_buffering off; client_max_body_size 0;"; };
  };

  # services nginx proxies under <name>.ethren.top
  apps = lib.filterAttrs (_: a: a ? port) catalog;

  # dashboard tile for a catalog entry
  tile = n: a: {
    ${a.title} = {
      href = a.url or "https://${n}.${domain}";
      description = a.desc;
      icon = a.icon;
      siteMonitor = a.health;
    } // lib.optionalAttrs (a ? widget) { inherit (a) widget; };
  };

  # These hosts are reachable from the LAN, from Tailscale and through the
  # Cloudflare tunnel (*.ethren.top). On the internet side they are
  # protected by Cloudflare Access; the apps themselves do NOT ask for a
  # login for connections from localhost (which is how tunnel traffic
  # arrives), so keep that Access policy in place.
  #
  # Plain-HTTP requests are redirected to HTTPS, except those that already
  # came in over HTTPS at Cloudflare (the tunnel delivers them as HTTP with
  # X-Forwarded-Proto: https; redirecting those would loop forever).
  httpsOnly = ''
    set $redirect_to_https "$scheme$http_x_forwarded_proto";
    if ($redirect_to_https = "http") {
      return 301 https://$host$request_uri;
    }
  '';

  # one host: https://<name>.ethren.top -> local port; `extra` is added to the
  # proxied location (per-service nginx tuning, e.g. buffering)
  arrHost = port: extra: {
    addSSL = true;                   # serve both :80 and :443; redirect handled in httpsOnly
    useACMEHost = domain;            # the wildcard certificate below
    extraConfig = httpsOnly;
    locations."/" = {
      proxyPass = "http://127.0.0.1:${toString port}";
      proxyWebsockets = true;
      # our own proxy headers instead of the NixOS defaults, so that
      # X-Forwarded-Proto carries the ORIGINAL scheme (https from Cloudflare)
      # and the apps build https:// redirect URLs
      recommendedProxySettings = false;
      extraConfig = ''
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $forwarded_proto;
        proxy_set_header X-Forwarded-Host $host;
        ${extra}
      '';
    };
  };
in
{
  # =====================================================================
  # How traffic reaches this server from outside:
  #   Cloudflare (DNS, TLS, Access)  ->  cloudflared tunnel  ->  nginx
  # =====================================================================

  # ---- nginx -----------------------------------------------------------
  services.nginx = {
    enable = true;
    recommendedTlsSettings = true;
    recommendedOptimisation = true;
    recommendedGzipSettings = true;
    recommendedProxySettings = true;

    # https if the request came in over HTTPS at Cloudflare or directly,
    # otherwise the scheme nginx itself received
    commonHttpConfig = ''
      map $http_x_forwarded_proto $forwarded_proto {
        default $scheme;
        https   https;
      }
    '';

    virtualHosts =
      (lib.mapAttrs' (n: a: lib.nameValuePair "${n}.${domain}" (arrHost a.port (a.nginx or ""))) apps)
      // {
        # the dashboard itself
        "home.${domain}" = arrHost 8082 "";

        # Catch-all: any host name without its own vhost goes to the dashboard.
        "_" = {
          default = true;
          addSSL = true;
          useACMEHost = domain;
          locations."/".return = "302 https://home.${domain}/";
        };
      };
  };
  networking.firewall.allowedTCPPorts = [ 80 443 ];

  # ---- Glances: system stats API for the dashboard's disk I/O widgets -------
  # (localhost only: it exposes system information without a login)
  services.glances = {
    enable = true;
    port = 61208;
    # --time 10: rates are averaged over 10 s windows instead of the default 2 s
    extraArgs = [ "--webserver" "--bind" "127.0.0.1" "--time" "10" ];
  };

  # ---- dashboard (https://gethomepage.dev) -------------------------------
  # Tiles are generated from the catalog above. No API keys: tiles show an
  # up/down dot (siteMonitor), and the qBittorrent widget needs no
  # credentials because qBittorrent skips its login for localhost.
  services.homepage-dashboard = {
    enable = true;
    listenPort = 8082;
    # Homepage rejects requests whose Host header is not listed here
    allowedHosts = "home.${domain},192.168.1.3:8082,localhost:8082,127.0.0.1:8082";

    settings = {
      title = "nix-server";
      theme = "dark";
      color = "slate";
      statusStyle = "dot";
      hideVersion = true;
    };

    widgets = [
      { resources = { cpu = true; memory = true; uptime = true; }; }
      { resources = { label = "Cache"; disk = "/mnt/cache"; }; }
      { resources = { label = "Storage"; disk = "/mnt/storage"; }; }
      { resources = { label = "Network"; network = true; }; }
      { datetime = { text_size = "xl"; format = { timeStyle = "short"; dateStyle = "medium"; hourCycle = "h23"; }; }; }
    ];

    services =
      (lib.mapAttrsToList (g: es: { ${g} = map (e: tile e.name e.value) es; })
        (lib.groupBy (e: e.value.group) (lib.attrsToList catalog)))
      # live read/write per drive, from Glances
      ++ [{
        "Disk I/O" = map (d: {
          ${d.title} = {
            description = d.desc;
            widget = { type = "glances"; url = "http://127.0.0.1:61208"; version = 4; metric = "disk:${d.dev}"; chart = false; refreshInterval = 10000; };
          };
        }) [
          # kernel device names can change between boots, so no roles in the labels
          # (find them with: findmnt -no SOURCE,TARGET /mnt/data/data1 /mnt/data/data2 /mnt/parity/parity1)
          { dev = "nvme0n1";   title = "nvme"; desc = "NVMe (system + cache)"; }
          { dev = "sdb";       title = "sdb";  desc = "HDD"; }
          { dev = "sdc";       title = "sdc";  desc = "HDD"; }
          { dev = "sdd";       title = "sdd";  desc = "HDD"; }
        ];
      }];
  };

  # ---- wildcard certificate for *.ethren.top (Cloudflare DNS challenge) ---
  security.acme = {
    acceptTerms = true;
    defaults.email = "felix@ethren.eu";   # expiry notices
    certs.${domain} = {
      domain = "*.${domain}";
      dnsProvider = "cloudflare";
      environmentFile = "/mnt/cache/lib/secrets/cloudflare-dns.env";
      group = "nginx";                    # lets nginx read the certificate
    };
  };

  # ---- Cloudflare tunnel ----------------------------------------------
  services.cloudflared = {
    enable = true;
    tunnels = {
      "18fa7566-5e9a-41ca-9f6a-0f509c34c24d" = {
        credentialsFile = "/home/felix/.cloudflared/18fa7566-5e9a-41ca-9f6a-0f509c34c24d.json";
        default = "http_status:404"; # fallback for unmatched routes
        ingress = {
          "plex.ethren.eu" = "http://localhost:32400";
          "vaultwarden.ethren.eu" = "http://localhost:8285";
          "nextcloud.ethren.eu" = "http://localhost:6398";
          "*.ethren.top" = "http://localhost:80";   # everything else goes through nginx
        };
      };
    };
  };
}
