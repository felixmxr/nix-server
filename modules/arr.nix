{ config, lib, pkgs, ... }:

{
  users.groups.media = { gid = 979; };   # pinned to the gid it already has, so other modules can refer to it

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

  # Prowlarr's NixOS module hardcodes DynamicUser = true, which gives it a
  # fresh ephemeral UID every reboot. Files it writes (indexer definition
  # YAMLs, its ASP.NET key ring) stay owned by the old UID and become
  # unreadable after the next reboot picks a new one. Pin it to a static
  # user like radarr/sonarr/qbittorrent already have; data was migrated
  # from /var/lib/prowlarr onto the cache tier to match their layout.
  users.groups.prowlarr = {};
  users.users.prowlarr = {
    isSystemUser = true;
    group = "prowlarr";
  };

  systemd.tmpfiles.rules = [
    "d /mnt/cache/lib/prowlarr 0750 prowlarr prowlarr -"
  ];

  systemd.services.prowlarr = {
    serviceConfig = {
      DynamicUser = lib.mkForce false;
      User = "prowlarr";
      Group = "prowlarr";
      ExecStart = lib.mkForce "${lib.getExe config.services.prowlarr.package} -nobrowser -data=/mnt/cache/lib/prowlarr";
    };
    unitConfig.RequiresMountsFor = lib.mkForce [ "/mnt/cache/lib/prowlarr" ];
  };


  # Lidarr: music manager. Runs in the media group (like the other arr apps)
  # and writes into /mnt/storage/media/files/music, which Plex reads.
  # Behind nginx as lidarr.<domain> (see ingress.nix); no firewall port needed.
  services.lidarr = {
    enable = true;
    group = "media";
    dataDir = "/mnt/cache/lib/lidarr";
  };
  # state dir on the cache tier, created as root (systemd-tmpfiles refuses
  # to create it below /mnt/cache/lib, which belongs to felix)
  systemd.services.lidarr = {
    serviceConfig.ExecStartPre = [ "+${pkgs.coreutils}/bin/install -d -o lidarr -g media -m 0750 /mnt/cache/lib/lidarr" ];
    unitConfig.RequiresMountsFor = [ "/mnt/cache/lib" "/mnt/storage/media/files/music" ];
  };
}
