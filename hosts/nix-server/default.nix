{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix

    ../../modules/base.nix
    ../../modules/storage.nix
    ../../modules/snapraid.nix
    ../../modules/plex.nix
    ../../modules/cloudflare.nix
    ../../modules/vaultwarden.nix
    ../../modules/smtptotelegram.nix
    ../../modules/arr.nix
    ../../modules/cache-tier.nix
    ../../modules/claude-remote-control.nix
    ../../modules/samba.nix
    ../../modules/nextcloud.nix
    ../../modules/tailscale.nix
    ../../modules/proxy.nix
    ../../modules/dns.nix

    #../../modules/services/immich.nix
    #../../modules/services/nextcloud.nix
  ];

  networking.hostName = "nix-server";

  system.stateVersion = "26.05";
}
