{ ... }:

let
  domain = "ethren.top";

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
    };
  };
in
{
  # Wildcard certificate for *.ethren.top via the Cloudflare DNS challenge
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

  services.nginx.virtualHosts = {
    "radarr.${domain}"      = arrHost 7878;
    "sonarr.${domain}"      = arrHost 8989;
    "prowlarr.${domain}"    = arrHost 9696;
    "qbittorrent.${domain}" = arrHost 8080;
  };
}
