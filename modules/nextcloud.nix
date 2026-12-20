{ config, lib, pkgs, ... }:

{
  # Fresh Nextcloud 33 install on top of the existing user files in
  # /mnt/storage/nextcloud/data (database is new; run `occ files:scan --all`
  # once after the first start so the old files get indexed).
  services.nextcloud = {
    enable = true;
    package = pkgs.nextcloud33;
    hostName = "nextcloud.ethren.eu";

    # state (config.php, apps) on the cache tier like the other services;
    # user files stay in the existing data directory
    home = "/mnt/cache/lib/nextcloud";
    datadir = "/mnt/storage/nextcloud";

    https = false; # TLS is terminated by Cloudflare; see trusted_proxies below
    maxUploadSize = "16G";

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
    { addr = "0.0.0.0"; port = 6398; }
  ];
  networking.firewall.allowedTCPPorts = [ 6398 ];

  # Existing data is owned by felix:1000 from the old container setup.
  # Hand it to the nextcloud user once, before the setup/upgrade job runs.
  systemd.services.nextcloud-data-chown = {
    description = "Give Nextcloud ownership of the existing data directory";
    wantedBy = [ "multi-user.target" ];
    before = [ "nextcloud-setup.service" "phpfpm-nextcloud.service" ];
    requiredBy = [ "nextcloud-setup.service" ];
    after = [ "local-fs.target" "systemd-tmpfiles-setup.service" ];
    unitConfig.RequiresMountsFor = [ "/mnt/storage/nextcloud/data" ];
    serviceConfig.Type = "oneshot";
    script = ''
      d=/mnt/storage/nextcloud/data
      if [ "$(stat -c %U "$d/felixmxr")" != "nextcloud" ]; then
        chown -R nextcloud:nextcloud "$d"
      fi
    '';
  };

  systemd.services.nextcloud-setup.unitConfig.RequiresMountsFor =
    [ "/mnt/storage/nextcloud/data" ];

  # The module no longer creates an admin user. Create "admin" (an administrator,
  # matching the existing data/admin directory) once, with the password from a
  # root-only file kept out of the repo. "felixmxr" is a normal, non-admin user.
  # Idempotent: does nothing once "admin" exists.
  systemd.services.nextcloud-create-users = {
    description = "Create the Nextcloud admin user and demote felixmxr to a normal user";
    wantedBy = [ "multi-user.target" ];
    after = [ "nextcloud-setup.service" ];
    requires = [ "nextcloud-setup.service" ];
    unitConfig.RequiresMountsFor = [ "/mnt/cache/lib/secrets" "/mnt/storage/nextcloud/data" ];
    serviceConfig = {
      Type = "oneshot";
      # Run as the nextcloud user (occ then runs directly, so the password
      # never passes through sudo and its logs). The root-only password file
      # is handed over as a systemd credential.
      User = "nextcloud";
      LoadCredential = "pass:/mnt/cache/lib/secrets/nextcloud-admin.pass";
    };
    path = [ config.services.nextcloud.occ pkgs.coreutils ];
    script = ''
      if ! nextcloud-occ user:info admin >/dev/null 2>&1; then
        d=/mnt/storage/nextcloud/data
        # Nextcloud refuses to create a user whose data directory already
        # exists, so move the old files aside, create the user, then put
        # the old files back (the fresh skeleton is kept as .new-skeleton).
        [ -e "$d/admin" ] && mv "$d/admin" "$d/admin.pre-nc33"
        OC_PASS="$(cat "$CREDENTIALS_DIRECTORY/pass")" \
          nextcloud-occ user:add --password-from-env --group admin --display-name admin admin
        if [ -e "$d/admin.pre-nc33" ]; then
          mv "$d/admin" "$d/admin.new-skeleton"
          mv "$d/admin.pre-nc33" "$d/admin"
          nextcloud-occ files:scan admin
        fi
        nextcloud-occ group:removeuser admin felixmxr || true
      fi
    '';
  };

  # Keep the PostgreSQL data on the cache tier (/mnt/cache/lib) so it is
  # covered by the nightly cache -> pool backup and never evicted.
  services.postgresql.dataDir = "/mnt/cache/lib/postgresql/${config.services.postgresql.package.psqlSchema}";

  systemd.tmpfiles.rules = [ "d /mnt/cache/lib/postgresql 0750 postgres postgres -" ];

  # One-time move of the existing cluster from /var/lib/postgresql/17.
  # Runs before PostgreSQL starts (so the database is not in use); the old
  # copy is left in place for you to delete later.
  systemd.services.postgresql-migrate-to-cache = {
    description = "Copy the PostgreSQL cluster to the cache tier (once)";
    wantedBy = [ "postgresql.service" ];
    before = [ "postgresql.service" ];
    unitConfig.RequiresMountsFor = [ "/mnt/cache/lib" ];
    serviceConfig.Type = "oneshot";
    path = [ pkgs.coreutils ];
    script = ''
      old=/var/lib/postgresql/${config.services.postgresql.package.psqlSchema}
      new=${config.services.postgresql.dataDir}
      if [ -e "$old/PG_VERSION" ] && [ ! -e "$new/PG_VERSION" ]; then
        mkdir -p "$new"
        cp -a "$old/." "$new/"
        chown postgres:postgres "$(dirname "$new")" "$new"
      fi
    '';
  };
}
