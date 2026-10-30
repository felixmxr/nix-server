{ config, lib, pkgs, ... }:

{
  users.groups.media = {};

  services.radarr = {
    enable = true;
    openFirewall = true; # or false + manual firewall rule if you don't want it exposed on LAN
    dataDir = "/mnt/cache/lib/radarr";
  };
  users.users.radarr.extraGroups = [ "media" ];

  services.sonarr = {
    enable = true;
    openFirewall = true; # or false + manual firewall rule if you don't want it exposed on LAN
    dataDir = "/mnt/cache/lib/sonarr";
  };
  users.users.sonarr.extraGroups = [ "media" ];


  services.qbittorrent = {
    enable = true;
    openFirewall = true;
    webuiPort = 8080;
    profileDir = "/mnt/cache/lib/qbittorrent";
    # torrentingPort = 6881; # default, adjust if needed
  };
  users.users.qbittorrent.extraGroups = [ "media" ];  # if using the native module
  systemd.services.qbittorrent.serviceConfig.PrivateUsers = lib.mkForce false;
  systemd.services.qbittorrent.unitConfig = {
   RequiresMountsFor = [ "/mnt/storage/media" ];
  };

  services.prowlarr = {
    enable = true;
    openFirewall = true; # opens port 9696
  };



}
