{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix

    ../../modules/base.nix
    ../../modules/storage.nix
    ../../modules/snapraid.nix
    ../../modules/plex.nix
    ../../modules/vaultwarden.nix
    ../../modules/smtptotelegram.nix
    ../../modules/arr.nix
    ../../modules/cache-tier.nix
    ../../modules/claude-remote-control.nix
    ../../modules/fileshares.nix
    ../../modules/nextcloud.nix
    ../../modules/tailscale.nix
    ../../modules/ingress.nix
    ../../modules/searxng.nix
    ../../modules/yubal.nix
    ../../modules/immich.nix
    ../../modules/cockpit.nix
    ../../modules/filebrowser.nix
    ../../modules/changedetection.nix
    ../../modules/paperless.nix
    ../../modules/scanner.nix
    ../../modules/pinchflat.nix
    ../../modules/jellyfin.nix
    ../../modules/ersatztv.nix
    ../../modules/docuseal.nix
    ../../modules/jumpbox.nix
    ../../modules/drive-status.nix
    ../../modules/tools.nix

    #../../modules/services/immich.nix
    #../../modules/services/nextcloud.nix
  ];

  networking.hostName = "nix-server";

  system.stateVersion = "26.05";
}
