{ pkgs, ... }:

# File Browser Quantum (https://github.com/gtsteffaniak/filebrowser): web file manager.
# The nixpkgs module services.filebrowser is for the ORIGINAL File Browser (JSON
# config), which is a different program, so this runs the Quantum binary directly.
# Served by nginx as files.<domain> (catalog in ingress.nix).
#
# Read-only on purpose: new users get view + download only, and the service
# cannot write to the media folders at all (ReadOnlyPaths). To allow uploads, drop
# ReadOnlyPaths and give the user the create/modify permissions in the web UI.
#
# First start: no admin password is set here, so Quantum generates a random one
# and logs it once (journalctl -u filebrowser-quantum | grep -i password); it
# must be changed at the first login. Self-registration is off.
let
  port = 8091;
  stateDir = "/mnt/cache/lib/filebrowser-quantum";   # on the cache tier like the other services

  config = (pkgs.formats.yaml { }).generate "filebrowser-quantum.yaml" {
    http = {
      listen = "127.0.0.1";                 # only nginx can reach it
      port = port;
      externalUrl = "https://files.ethren.top";
      trustProxyHeaders = true;             # safe: it listens on localhost only
    };
    server = {
      database.path = "${stateDir}/database.sqlite";
      cacheDir = "${stateDir}/cache";
      sources = [
        # Only the media library. NOT /mnt/storage itself: that also contains the btrfs
        # snapshots (/.snapshots, a full copy of both disks per snapshot), Nextcloud data,
        # Time Machine bundles and service state, which should not be indexed or browsable.
        { path = "/mnt/storage/media/files"; name = "media"; config.defaultEnabled = true; }
      ];
    };
    auth.methods.password = { enabled = true; minLength = 8; signup = false; };
    integrations.media.ffmpegPath = "${pkgs.ffmpeg}/bin";   # video thumbnails
  };
in
{
  users.groups.filebrowser = { };
  users.users.filebrowser = {
    isSystemUser = true;
    group = "filebrowser";
    extraGroups = [ "media" ];             # can read what the media apps wrote
  };

  systemd.tmpfiles.rules = [ "d ${stateDir} 0750 filebrowser filebrowser -" ];

  systemd.services.filebrowser-quantum = {
    description = "File Browser Quantum";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];
    unitConfig.RequiresMountsFor = [ "/mnt/storage/media/files" stateDir ];
    serviceConfig = {
      ExecStart = "${pkgs.filebrowser-quantum}/bin/filebrowser-quantum -c ${config}";
      User = "filebrowser";
      Group = "filebrowser";
      ReadWritePaths = [ stateDir ];
      WorkingDirectory = stateDir;
      Restart = "on-failure";

      ReadOnlyPaths = [ "/mnt/storage/media/files" ];
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      NoNewPrivileges = true;
    };
  };
}
