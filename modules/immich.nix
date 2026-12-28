{ ... }:

# Immich (https://immich.app): photo and video library.
#
# Storage layout (see ingress.nix for the nginx host + dashboard tile):
#   mediaLocation  /mnt/storage/immich   new uploads go to the cache first (mergerfs "ff");
#                                        the nightly job copies them to the pool and later
#                                        evicts what has not been read for 7 days
#   thumbs/        bind-mounted from /mnt/cache/lib/immich/thumbs        -> stays on the NVMe
#   encoded-video/ bind-mounted from /mnt/cache/lib/immich/encoded-video -> stays on the NVMe
# ("lib" is exempt from the nightly eviction, but still backed up to the pool.)
#
# The folders must exist before these mounts can work; see the one-time
# commands that go with this change.
{
  services.immich = {
    enable = true;
    host = "127.0.0.1";                   # nginx is the only way in
    mediaLocation = "/mnt/storage/immich";

    # machine learning (smart search, faces) is off: its Python dependency "openexr" does not
    # build in this nixpkgs (scikit-build-core too old). It also saves ~1-3 GB of RAM.
    machine-learning.enable = false;
  };

  fileSystems."/mnt/storage/immich/thumbs" = {
    device = "/mnt/cache/lib/immich/thumbs";
    fsType = "none";
    options = [ "bind" ];
  };
  fileSystems."/mnt/storage/immich/encoded-video" = {
    device = "/mnt/cache/lib/immich/encoded-video";
    fsType = "none";
    options = [ "bind" ];
  };

  # never start without the two bind mounts (it would write thumbnails to the wrong place)
  systemd.services.immich-server.unitConfig.RequiresMountsFor = [
    "/mnt/storage/immich/thumbs"
    "/mnt/storage/immich/encoded-video"
  ];
}
