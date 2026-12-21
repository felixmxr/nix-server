{ config, lib, pkgs, ... }:

{
  # Nextcloud 35 on top of the existing user files in /mnt/storage/nextcloud/data.
  # (Initial setup — chown of the old data, creating the "admin" user, moving the
  # database to the cache tier — was done once and is no longer needed here.)
  services.nextcloud = {
    enable = true;
    package = pkgs.nextcloud35;
    hostName = "nextcloud.ethren.eu";

    # state (config.php, apps) on the cache tier like the other services;
    # user files stay in the existing data directory
    home = "/mnt/cache/lib/nextcloud";
    datadir = "/mnt/storage/nextcloud";

    https = false; # TLS is terminated by Cloudflare; see trusted_proxies below
    maxUploadSize = "16G";

    # allow installing apps from the Nextcloud app store (writable apps dir under home)
    appstoreEnable = true;

    database.createLocally = true;
    config = {
      dbtype = "pgsql";
    };

    configureRedis = true;
    caching.apcu = true;

    settings = {
      trusted_domains = [ "192.168.1.3" "nix-server" ];
      trusted_proxies = [ "127.0.0.1" "::1" ];
      overwriteprotocol = "https";
      "overwrite.cli.url" = "https://nextcloud.ethren.eu";
      default_phone_region = "DE";
      maintenance_window_start = 5;
    };
  };

  # Serve Nextcloud on port 6398 instead of 80/443
  services.nginx.virtualHosts."nextcloud.ethren.eu".listen = [
    { addr = "0.0.0.0"; port = 80; }
    { addr = "0.0.0.0"; port = 6398; }
  ];
  networking.firewall.allowedTCPPorts = [ 6398 ];

  systemd.services.nextcloud-setup.unitConfig.RequiresMountsFor =
    [ "/mnt/storage/nextcloud/data" ];

  # systemd-tmpfiles refuses to create store-apps here ("unsafe path transition":
  # /mnt/cache/lib is owned by felix, the Nextcloud dir by nextcloud), so create
  # the writable app-store directory as root before the setup job runs.
  systemd.services.nextcloud-setup.serviceConfig.ExecStartPre = [
    "+${pkgs.coreutils}/bin/install -d -o nextcloud -g nextcloud -m 0750 ${config.services.nextcloud.home}/store-apps"
  ];

  # Keep the PostgreSQL data on the cache tier (/mnt/cache/lib) so it is
  # covered by the nightly cache -> pool backup and never evicted.
  services.postgresql.dataDir = "/mnt/cache/lib/postgresql/${config.services.postgresql.package.psqlSchema}";

  systemd.tmpfiles.rules = [ "d /mnt/cache/lib/postgresql 0750 postgres postgres -" ];
}
