{ config, lib, ... }:

let
  domain = "ethren.eu";

  # Only the home LAN and the tailnet may use these hosts. Traffic that
  # comes in through the Cloudflare tunnel reaches nginx from 127.0.0.1, so
  # it never matches. These hosts deliberately use the real TCP peer address
  # (no real_ip rewriting), so no header can make a request look local.
  lanOnly = ''
    allow 192.168.1.0/24;
    allow 100.64.0.0/10;
    allow fd7a:115c:a1e0::/48;
    deny all;
  '';

  # On the public hosts, take the real client address from CF-Connecting-IP
  # (set by Cloudflare, and only trusted when it comes from the local tunnel)
  # so logs and fail2ban see the visitor instead of 127.0.0.1.
  publicRealIp = ''
    set_real_ip_from 127.0.0.1;
    real_ip_header CF-Connecting-IP;
  '';

  # a host that proxies to a local service port and is LAN/tailnet only
  localApp = port: {
    extraConfig = lanOnly;
    locations."/" = {
      proxyPass = "http://127.0.0.1:${toString port}";
      proxyWebsockets = true;
    };
  };
in
{
  services.nginx = {
    enable = true;

    virtualHosts = {
      # ---- public (reachable through the Cloudflare tunnel) ----
      "plex.${domain}" = {
        extraConfig = publicRealIp;
        locations."/" = {
          proxyPass = "http://127.0.0.1:32400";
          proxyWebsockets = true;
          extraConfig = ''
            proxy_buffering off;
            client_max_body_size 0;
          '';
        };
      };

      "vaultwarden.${domain}" = {
        extraConfig = publicRealIp;
        locations."/" = {
          proxyPass = "http://127.0.0.1:8285";
          proxyWebsockets = true;
        };
      };

      # the vhost itself is defined by the nextcloud module; add the real-IP part
      "nextcloud.${domain}".extraConfig = publicRealIp;

      # ---- home LAN / tailnet only ----
      "radarr.${domain}" = localApp 7878;
      "sonarr.${domain}" = localApp 8989;
      "prowlarr.${domain}" = localApp 9696;
      "qbittorrent.${domain}" = localApp 8080;
    };
  };
}
