{ pkgs, lib, ... }:

let
  domain = "ethren.top";

  # One entry per service. Add a line here and you get the nginx host
  # <name>.ethren.top AND its link on the landing page.
  apps = {
    radarr      = { port = 7878; title = "Radarr";      desc = "Movies"; };
    sonarr      = { port = 8989; title = "Sonarr";      desc = "TV shows"; };
    prowlarr    = { port = 9696; title = "Prowlarr";    desc = "Indexers"; };
    qbittorrent = { port = 8080; title = "qBittorrent"; desc = "Downloads"; };
  };

  # services that live on other host names (not proxied by this file)
  external = [
    { title = "Plex";        url = "https://plex.ethren.eu";        desc = "Media server"; }
    { title = "Vaultwarden"; url = "https://vaultwarden.ethren.eu"; desc = "Passwords"; }
    { title = "Nextcloud";   url = "https://nextcloud.ethren.eu";   desc = "Files"; }
  ];

  card = { title, url, desc }:
    ''<a class="card" href="${url}"><b>${title}</b><span>${desc}</span></a>'';

  landing = pkgs.writeTextDir "index.html" ''
    <!doctype html>
    <html lang="en"><head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <meta name="color-scheme" content="light dark">
    <title>nix-server</title>
    <style>
      body { font: 16px/1.4 system-ui, sans-serif; max-width: 52rem; margin: 3rem auto; padding: 0 1rem; }
      h1 { font-weight: 600; }
      .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(11rem, 1fr)); gap: .75rem; }
      .card { display: flex; flex-direction: column; gap: .2rem; padding: .9rem 1rem; border: 1px solid #8884;
              border-radius: .6rem; text-decoration: none; color: inherit; }
      .card:hover { border-color: #888; background: #8881; }
      .card span { opacity: .65; font-size: .9rem; }
    </style></head><body>
    <h1>nix-server</h1>
    <div class="grid">
    ${lib.concatStrings (lib.mapAttrsToList
        (n: a: card { inherit (a) title desc; url = "https://${n}.${domain}"; }) apps)}
    ${lib.concatMapStrings card external}
    </div>
    </body></html>
  '';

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

  # one host: https://<name>.ethren.top -> local port
  arrHost = port: {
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
      (lib.mapAttrs' (n: a: lib.nameValuePair "${n}.${domain}" (arrHost a.port)) apps)
      // {
        # Catch-all: any host name without its own vhost shows the link page;
        # any other path on those names is a 404.
        "_" = {
          default = true;
          addSSL = true;
          useACMEHost = domain;
          root = landing;
          # serve index.html for "/" only; every other path is a 404
          locations."/" = {
            index = "index.html";
            tryFiles = "$uri $uri/ =404";
          };
        };
      };
  };
  networking.firewall.allowedTCPPorts = [ 80 443 ];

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
