{ pkgs, lib, ... }:

let
  domain = "ethren.top";

  # the service catalog lives in catalog.nix (shared with tools.nix)
  catalog = import ./catalog.nix;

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

      # How is the visitor connected? (shown as a badge on the dashboard, see /whoami below)
      # Tunnel traffic comes from cloudflared on this machine (127.0.0.1) and carries the real
      # visitor address in the CF-Connecting-IP header.
      geo $conn_net {
        default          other;
        127.0.0.1        tunnel;
        192.168.1.0/24   lan;
        100.64.0.0/10    tailscale;
      }
      map "$conn_net:$http_cf_connecting_ip" $conn_label {
        default            "Unknown";
        "~^lan:"           "Local network";
        "~^tailscale:"     "Tailscale";
        "~^tunnel:.+"      "Cloudflare";
        "tunnel:"          "This server";
      }
      map $http_cf_connecting_ip $conn_ip {
        ""      $remote_addr;
        default $http_cf_connecting_ip;
      }
    '';

    virtualHosts =
      (lib.mapAttrs' (n: a: lib.nameValuePair "${n}.${domain}" (arrHost a.port (a.nginx or ""))) apps)
      // {
        # the dashboard itself
        "home.${domain}" = let home = arrHost 8082 ""; in lib.recursiveUpdate home {
          # plain text "<how> (<address>)", read by the badge script in the dashboard (customJS)
          locations."= /whoami".extraConfig = ''
            default_type text/plain;
            add_header Cache-Control "no-store" always;
            return 200 "$conn_label ($conn_ip)";
          '';
          # the dashboard's custom.js must never be cached (Cloudflare caches *.js by default and
          # kept serving an old empty copy)
          locations."= /api/config/custom.js" = home.locations."/" // {
            extraConfig = home.locations."/".extraConfig + ''
              add_header Cache-Control "no-store" always;
            '';
          };
        };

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

    # small badge in the top-right corner: how this browser is connected to the server
    # (from nginx's /whoami). It is added outside the dashboard's own page content, so the
    # dashboard does not remove it when it redraws.
    customJS = ''
      fetch("/whoami", { cache: "no-store" })
        .then((r) => (r.ok ? r.text() : ""))
        .then((t) => {
          if (!t) return;
          const b = document.createElement("div");
          b.textContent = t;
          b.style.cssText = "position:fixed;right:12px;top:8px;z-index:9999;padding:4px 10px;" +
            "border-radius:12px;font:12px sans-serif;background:rgba(30,41,59,.85);color:#cbd5e1;" +
            "border:1px solid rgba(148,163,184,.35);pointer-events:none";
          document.body.appendChild(b);
        })
        .catch((e) => console.warn("connection badge:", e));
    '';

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
      # start/stop the heavier services by hand to save memory: each tile opens that service
      # in Cockpit (Start / Stop buttons, asks for the felix password); the status dot shows
      # whether the service is answering
      ++ [{
        "Service control" = map (s: {
          ${s.title} = {
            href = "https://cockpit.${domain}/system/services#/${s.unit}";
            description = "Start / stop (Cockpit)";
            icon = s.icon;
            siteMonitor = s.health;
          };
        }) [
          { title = "VS Code service";  unit = "openvscode-server.service"; icon = "vscode";      health = "http://127.0.0.1:8100/version"; }
          { title = "ErsatzTV service"; unit = "ersatztv.service";          icon = "ersatztv";    health = "http://127.0.0.1:8409/"; }
          { title = "Jump box service"; unit = "podman-jumpbox.service";    icon = "firefox";     health = "http://127.0.0.1:3010/"; }
          { title = "Jellyfin service"; unit = "jellyfin.service";          icon = "jellyfin";    health = "http://127.0.0.1:8096/health"; }
        ];
      }]
      # live read/write per drive, from Glances
      ++ [{
        "Disk I/O" = (map (d: {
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
        ]) ++ [{
          # one compact tile for the sleep state of the three HDDs (drive-status.nix; read
          # without waking the drives)
          "Drive power" = {
            description = "Which disk is which, and is it asleep";
            widget = {
              type = "customapi";
              url = "http://127.0.0.1:8095/drives.json";
              refreshInterval = 15000;
              mappings = map (role: { field = role; label = role; format = "text"; }) [ "data1" "data2" "parity" ];
            };
          };
        }];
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
