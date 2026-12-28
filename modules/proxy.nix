{ ... }:

let
  domain = "server.ethren.eu";

  # Only the home LAN and the tailnet may open these hosts. Anything coming
  # through the Cloudflare tunnel arrives from 127.0.0.1 and is refused.
  lanOnly = ''
    allow 192.168.1.0/24;
    allow 100.64.0.0/10;
    allow fd7a:115c:a1e0::/48;
    deny all;
  '';

  # one host: https://<name>.server.ethren.eu -> local port
  arrHost = port: {
    forceSSL = true;                 # port 80 redirects to https
    useACMEHost = domain;            # the wildcard certificate below
    extraConfig = lanOnly;
    locations."/" = {
      proxyPass = "http://127.0.0.1:${toString port}";
      proxyWebsockets = true;
    };
  };
in
{
  # Wildcard certificate for *.server.ethren.eu via the Cloudflare DNS challenge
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
