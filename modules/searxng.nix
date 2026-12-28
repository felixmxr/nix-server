{ pkgs, ... }:

# SearXNG (https://docs.searxng.org): private meta search engine, bound to
# localhost and served by nginx as searxng.<domain> (see the catalog in
# ingress.nix). The secret key is generated on first start and kept outside
# the repo and the Nix store.
{
  services.searx = {
    enable = true;
    environmentFile = "/var/lib/searx-secret/env";   # SEARX_SECRET_KEY=...

    settings = {
      use_default_settings = true;
      server = {
        bind_address = "127.0.0.1";
        port = 8888;
        secret_key = "$SEARX_SECRET_KEY";             # filled in from the env file
        base_url = "https://searxng.ethren.top/";
        limiter = false;                              # private instance, no bot limiter needed
        image_proxy = true;
      };
    };
  };

  systemd.services.searx-secret = {
    description = "Generate the SearXNG secret key (once)";
    before = [ "searx-init.service" "searx.service" ];
    requiredBy = [ "searx-init.service" "searx.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      StateDirectory = "searx-secret";
      StateDirectoryMode = "0700";
    };
    script = ''
      f=/var/lib/searx-secret/env
      if [ ! -s "$f" ]; then
        umask 077
        echo "SEARX_SECRET_KEY=$(${pkgs.openssl}/bin/openssl rand -hex 32)" > "$f"
      fi
    '';
  };
}
