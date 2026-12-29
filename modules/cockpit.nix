{ ... }:

# Cockpit (https://cockpit-project.org): web admin console. Used mainly to start
# the nightly cache job and read its log (Services -> nightly-cache). Served by
# nginx as cockpit.<domain> (see the catalog in ingress.nix); nginx terminates
# TLS and Cloudflare Access protects it from outside. Logging in uses the
# normal system password of the user (felix), and starting a service asks for
# it again (root action).
{
  services.cockpit = {
    enable = true;
    port = 9090;                 # firewall stays closed: only nginx (localhost) and Tailscale reach it
    showBanner = false;          # do not touch /etc/issue and the motd
    allowed-origins = [
      "https://cockpit.ethren.top"
      "wss://cockpit.ethren.top"
    ];
    settings.WebService = {
      AllowUnencrypted = true;               # nginx talks plain HTTP to it on localhost
      ProtocolHeader = "X-Forwarded-Proto";  # so cockpit knows the browser used https
    };
  };
}
