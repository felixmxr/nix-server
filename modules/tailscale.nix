{ config, pkgs, ... }:

{
  services.tailscale = {
    enable = true;
    openFirewall = true; # UDP 41641 for direct connections
  };

  # Let devices on the tailnet reach the services on this server
  # (plex, samba, nextcloud, ...) without opening each port separately.
  networking.firewall.trustedInterfaces = [ "tailscale0" ];
}
