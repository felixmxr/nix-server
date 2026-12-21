{ pkgs, inputs, ... }:

let
  snapraid-btrfs = pkgs.writeShellApplication {
    name = "snapraid-btrfs";

    runtimeInputs = with pkgs; [
      snapraid
      snapper
      bash
      gawk
      gnused
      gnugrep
      coreutils
    ];

    text = builtins.readFile "${inputs.snapraid-btrfs}/snapraid-btrfs";
  };
in
{
  environment.systemPackages = [
    snapraid-btrfs
  ];

  services.snapraid = {
    enable = true;

    dataDisks = {
      d1 = "/mnt/data/data1";
      d2 = "/mnt/data/data2";
    };

    parityFiles = [
      "/mnt/parity/parity1/snapraid.parity"
    ];

    contentFiles = [
      "/mnt/content/data1/snapraid.content"
      "/mnt/content/data2/snapraid.content"
    ];

    exclude = [
      "*.unrecoverable"
      "/lost+found/"
      "/.Trash-*/"
      "/tmp/"
      "/Downloads/*"
    ];
  };

  # The nightly-cache service (modules/cache-tier.nix) runs `snapraid-btrfs sync`
  # itself once services are stopped and the cache tier has been moved, so the
  # generic timeline timer stays off and the standalone sync timer is disabled
  # below. NUMBER_LIMIT bounds the pre/post snapshots snapraid-btrfs creates
  # each run (cleaned up via its `-C number` flag).
  services.snapper.configs = {
    data1 = {
      SUBVOLUME = "/mnt/data/data1";
      FSTYPE = "btrfs";

      ALLOW_GROUPS = [ "storage" ];
      SYNC_ACL = true;

      TIMELINE_CREATE = false;
      TIMELINE_CLEANUP = false;
      NUMBER_CLEANUP = true;
      NUMBER_LIMIT = 14;
    };

    data2 = {
      SUBVOLUME = "/mnt/data/data2";
      FSTYPE = "btrfs";

      ALLOW_GROUPS = [ "storage" ];
      SYNC_ACL = true;

      TIMELINE_CREATE = false;
      TIMELINE_CLEANUP = false;
      NUMBER_CLEANUP = true;
      NUMBER_LIMIT = 14;
    };
  };

  # Sync now runs from inside nightly-cache (after the cache-tier move, while
  # the arr/plex/vaultwarden services are stopped) instead of on its own
  # schedule against a live filesystem.
  systemd.services.snapraid-sync.enable = false;
  systemd.timers.snapraid-sync.enable = false;
}
