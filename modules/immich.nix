{ inputs, pkgs, ... }:

let
  # nixpkgs-unstable is used only for Immich (module and package, which includes machine learning)
  unstable = import inputs.nixpkgs-unstable { system = pkgs.stdenv.hostPlatform.system; config.allowUnfree = true; };
in

# Immich (https://immich.app): photo and video library.
#
# Storage layout (see ingress.nix for the nginx host + dashboard tile):
#   mediaLocation  /mnt/storage/immich   new uploads go to the cache first (mergerfs "ff");
#                                        the nightly job copies them to the pool and then
#                                        removes them from the cache (NOCACHE in cache-tier.nix)
#   thumbs/        bind-mounted from /mnt/cache/lib/immich/thumbs        -> stays on the NVMe
#   encoded-video/ bind-mounted from /mnt/cache/lib/immich/encoded-video -> stays on the NVMe
# ("lib" is exempt from the nightly eviction, but still backed up to the pool.)
#
# The folders must exist before these mounts can work; see the one-time
# commands that go with this change.
{
  # take Immich (module AND package) from nixpkgs-unstable, which has 4.x (26.11 only has 3.4.x)
  disabledModules = [ "services/web-apps/immich.nix" ];
  imports = [ "${inputs.nixpkgs-unstable}/nixos/modules/services/web-apps/immich.nix" ];

  services.immich = {
    package = unstable.immich;
    enable = true;
    host = "0.0.0.0";                     # also reachable directly: http://192.168.1.3:2283 (LAN)
    openFirewall = true;
    mediaLocation = "/mnt/storage/immich";

    # machine learning (smart search, faces, OCR): the stable nixpkgs cannot build its Python
    # dependency "openexr", but the unstable build works. Uses roughly 1-3 GB of RAM.
    machine-learning.enable = true;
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
