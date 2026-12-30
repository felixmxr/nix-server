{ lib, ... }:

# Small self-hosted tools: BentoPDF, Gatus (uptime monitor), OpenSpeedTest and code-server.
# Dashboard tiles and the uptime checks below come from the catalog in catalog.nix.
let
  catalog = import ./catalog.nix;   # services to monitor
  domain = "ethren.top";   # same domain / wildcard certificate as ingress.nix

  # same rule as in ingress.nix: redirect plain http to https, unless the request
  # already came in over https at Cloudflare (the tunnel delivers those as http)
  httpsOnly = ''
    set $redirect_to_https "$scheme$http_x_forwarded_proto";
    if ($redirect_to_https = "http") {
      return 301 https://$host$request_uri;
    }
  '';
in
{
  # BentoPDF: browser-side PDF toolkit. A static site: the module only adds an
  # nginx host, so there is no service to run.
  services.bentopdf = {
    enable = true;
    domain = "pdf.${domain}";
    nginx = {
      enable = true;
      virtualHost = {
        addSSL = true;               # :80 and :443, same pattern as the proxied hosts
        useACMEHost = domain;        # the wildcard certificate (see ingress.nix)
        extraConfig = httpsOnly;
      };
    };
  };

  # ---- Gatus: uptime monitor with alerts (https://gatus.io) -------------------
  # Checks every catalog service on its health URL, the public Cloudflare routes,
  # the local DNS server, Samba and the wildcard certificate. Alerts go out as
  # mail to the local SMTP bridge (127.0.0.1:25 -> Telegram), the same path smartd
  # uses, so no extra secret is needed. History is kept in SQLite (/var/lib/gatus).
  services.gatus =
    let
      alert = [{
        type = "email";
        failure-threshold = 3;       # 3 failed checks in a row ...
        success-threshold = 2;       # ... and 2 good ones to call it resolved
        send-on-resolved = true;
        description = "health check failed";
      }];

      # one check per catalog service (the "nightly" tile only repeats the Cockpit link)
      local = lib.mapAttrsToList
        (n: a: {
          name = a.title;
          group = "Local services";
          url = a.health;
          interval = "60s";
          conditions = [ "[STATUS] == 200" ];
          alerts = alert;
        })
        (lib.filterAttrs (n: _: n != "nightly") catalog);

      # the routes that go out through Cloudflare and back (catches a broken tunnel)
      public = map
        (e: {
          name = "${e.name} (public)";
          group = "Public routes";
          url = e.url;
          interval = "120s";
          conditions = [ "[STATUS] < 500" "[CERTIFICATE_EXPIRATION] > 72h" ];
          alerts = alert;
        })
        [
          { name = "Plex"; url = "https://plex.ethren.eu/identity"; }
          { name = "Vaultwarden"; url = "https://vaultwarden.ethren.eu/alive"; }
          { name = "Nextcloud"; url = "https://nextcloud.ethren.eu/status.php"; }
        ];

      infra = [
        {
          name = "Local DNS (AdGuard)";
          group = "Infrastructure";
          url = "192.168.1.4";
          dns = { query-name = "home.ethren.top"; query-type = "A"; };
          interval = "60s";
          conditions = [ "[DNS_RCODE] == NOERROR" "[BODY] == 192.168.1.3" ];
          alerts = alert;
        }
        {
          name = "Samba";
          group = "Infrastructure";
          url = "tcp://127.0.0.1:445";
          interval = "60s";
          conditions = [ "[CONNECTED] == true" ];
          alerts = alert;
        }
        {
          name = "Wildcard certificate (ethren.top)";
          group = "Infrastructure";
          url = "https://home.ethren.top/";
          interval = "6h";
          # renewal starts 30 days before expiry; less than 14 days left means it failed
          conditions = [ "[CERTIFICATE_EXPIRATION] > 336h" ];
          alerts = alert;
        }
      ];
    in
    {
      enable = true;
      settings = {
        web = { address = "127.0.0.1"; port = 8093; };
        storage = { type = "sqlite"; path = "/mnt/cache/lib/gatus/data.db"; };
        # nightly-cache stops most services from 03:00; Gatus pauses ALL checks and alerts
        # during this window (Gatus has no per-endpoint maintenance)
        maintenance = { enabled = true; start = "03:00"; duration = "2h"; timezone = "Europe/Vienna"; };
        ui = {
          title = "nix-server status";
          header = "nix-server";
          default-sort-by = "group";
          buttons = [{ name = "Dashboard"; link = "https://home.ethren.top"; }];
        };
        alerting.email = {
          from = "gatus@nix-server";
          host = "127.0.0.1";
          port = 25;
          to = "felix@ethren.eu";
          client.insecure = true;      # local plain SMTP bridge
        };
        endpoints = local ++ public ++ infra;
      };
    };

  # OpenSpeedTest (https://openspeedtest.com): browser speed test against this
  # server. There is no NixOS module, so it runs as a container (podman), bound
  # to localhost only; nginx serves it as speedtest.<domain> (catalog.nix has the
  # entry, including the nginx tuning for accurate measurements).
  virtualisation.oci-containers.containers.openspeedtest = {
    image = "docker.io/openspeedtest/latest:latest";
    autoStart = true;
    ports = [ "127.0.0.1:3000:3000" ];
  };

  # openvscode-server: VS Code in the browser at code.<domain> (nginx host + tile from the catalog).
  # (code-server is not in the binary cache and would be compiled here; this one is prebuilt.)
  #
  # SECURITY: it runs as felix with a full terminal, and felix has passwordless sudo for
  # nixos-rebuild and systemctl, so access here is effectively root-level control of the
  # server. It is protected by nginx basic auth plus Cloudflare Access from outside.
  # The password hash is NOT in this repo: /mnt/cache/lib/secrets/code.htpasswd (root:nginx 640).
  # The port is bound to 127.0.0.1, so nginx is the only way in and the token is turned off.
  services.openvscode-server = {
    enable = true;
    user = "felix";
    group = "users";
    host = "127.0.0.1";                       # only nginx can reach it
    port = 8100;
    telemetryLevel = "off";
    withoutConnectionToken = true;            # login is nginx basic auth (see the code entry in catalog.nix)
    serverDataDir = "/mnt/cache/lib/openvscode-server/data";
    extensionsDir = "/mnt/cache/lib/openvscode-server/extensions";
    extraArguments = [ "--default-folder=/home/felix/nix-server" ];
  };

  # State of gatus and openvscode-server on the cache tier (like the other services).
  # Gatus normally runs as a DynamicUser with /var/lib/private/gatus, so it gets a
  # fixed user here to be able to write to /mnt/cache/lib/gatus.
  users.users.gatus = { isSystemUser = true; group = "gatus"; };
  users.groups.gatus = { };
  systemd.services.gatus.serviceConfig = {
    DynamicUser = lib.mkForce false;
    StateDirectory = lib.mkForce null;
  };
  systemd.services.gatus.unitConfig.RequiresMountsFor = [ "/mnt/cache/lib" ];
  systemd.tmpfiles.rules = [
    "d /mnt/cache/lib/gatus 0750 gatus gatus -"
    "d /mnt/cache/lib/openvscode-server 0700 felix users -"
  ];
}
