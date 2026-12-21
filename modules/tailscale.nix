{ config, pkgs, ... }:

{
  services.tailscale = {
    enable = true;
    openFirewall = true; # UDP 41641 for direct connections

    # IP forwarding + loose reverse-path filtering, needed for a subnet
    # router and an exit node
    useRoutingFeatures = "server";

    # Applied with `tailscale set` once tailscaled is up (no auth key needed).
    # The advertised routes and exit node still have to be approved in the
    # Tailscale admin console.
    extraSetFlags = [
      "--ssh"
      "--advertise-routes=192.168.1.0/24"
      "--advertise-exit-node"
    ];
  };

  # Let devices on the tailnet reach the services on this server
  # (plex, samba, nextcloud, ...) without opening each port separately.
  networking.firewall.trustedInterfaces = [ "tailscale0" ];
}
