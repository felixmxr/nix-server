{ ... }:

# changedetection.io: watches web pages and tells you when they change.
# Served by nginx as changedetection.<domain> (catalog in ingress.nix).
#
# No headless browser (playwrightSupport / webDriverSupport are off): they run
# Chromium, which is heavy for this server's RAM. Without it, pages that need
# JavaScript to render are fetched as plain HTML; turn playwrightSupport on
# later if you need those.
#
# It has no login until you set a password in its Settings -> General.
{
  services.changedetection-io = {
    enable = true;
    listenAddress = "127.0.0.1";                    # nginx is the only way in
    port = 5000;
    baseURL = "https://changedetection.ethren.top"; # used in notification links
    behindProxy = true;                             # trust X-Forwarded-* from nginx
    datastorePath = "/mnt/cache/lib/changedetection-io";   # on the cache tier like the other services
  };
}
