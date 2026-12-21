{ config, lib, ... }:

# DNS for this server's own subdomains only. It answers for ethren.eu and
# refuses every other name, so it must not be used as a general resolver:
# point your router at it with *conditional forwarding for ethren.eu*
# (and Tailscale "split DNS" for ethren.eu -> 100.76.5.69), not as the
# main DNS server.
{
  services.dnsmasq = {
    enable = true;
    # do not make this machine's own lookups depend on dnsmasq
    resolveLocalQueries = false;

    settings = {
      # no system resolv.conf upstreams: names outside ethren.eu get REFUSED
      no-resolv = true;
      no-hosts = true;
      domain-needed = true;
      bogus-priv = true;
      cache-size = 1000;

      # listen on the LAN and the tailnet (bind-dynamic copes with
      # interfaces that appear later, like tailscale0)
      bind-dynamic = true;
      interface = [ "lo" "eno1" "tailscale0" ];

      # the only upstream, used only for ethren.eu names we do not override
      # (plex / vaultwarden / nextcloud keep resolving to their public records)
      server = [
        "/ethren.eu/1.1.1.1"
        "/ethren.eu/9.9.9.9"
      ];

      # LAN/tailnet-only services: resolve to this server
      address = [
        "/radarr.ethren.eu/192.168.1.3"
        "/sonarr.ethren.eu/192.168.1.3"
        "/prowlarr.ethren.eu/192.168.1.3"
        "/qbittorrent.ethren.eu/192.168.1.3"
      ];
    };
  };

  # DNS on the LAN interface only (tailscale0 is already trusted)
  networking.firewall.interfaces.eno1.allowedUDPPorts = [ 53 ];
  networking.firewall.interfaces.eno1.allowedTCPPorts = [ 53 ];
}
