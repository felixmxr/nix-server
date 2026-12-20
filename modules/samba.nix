{ config, lib, pkgs, ... }:

{
  # Samba login user. Needs a unix account to authenticate against; no shell, no home.
  users.groups.felixmxr = {};
  users.users.felixmxr = {
    isSystemUser = true;
    group = "felixmxr";
    shell = "${pkgs.shadow}/bin/nologin";
  };

  services.samba = {
    enable = true;
    openFirewall = true;
    settings = {
      global = {
        "server string" = "nix-server";
        "map to guest" = "never";
        "server min protocol" = "SMB2";
      };
      felixmxr = {
        path = "/mnt/storage/nextcloud/data/felixmxr/files";
        browseable = "yes";
        "read only" = "no";
        "valid users" = "felixmxr";
        # files in the nextcloud data dir are owned by the nextcloud user
        "force user" = "nextcloud";
        "force group" = "nextcloud";
        "create mask" = "0644";
        "directory mask" = "0755";
      };
      media = {
        path = "/mnt/storage/media/files";
        browseable = "yes";
        "read only" = "yes";
        "valid users" = "felixmxr";
        "force user" = "felix";
        "force group" = "users";
      };
    };
  };

  # The samba password is kept out of the repo/nix store: it is read from a
  # root-only file on the cache tier and (re)applied to Samba's passdb on boot.
  systemd.services.samba-felixmxr-user = {
    description = "Set Samba password for felixmxr";
    wantedBy = [ "multi-user.target" ];
    before = [ "samba-smbd.service" ];
    after = [ "local-fs.target" ];
    unitConfig.RequiresMountsFor = [ "/mnt/cache/lib/secrets" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      pw=$(cat /mnt/cache/lib/secrets/samba-felixmxr.pass)
      printf '%s\n%s\n' "$pw" "$pw" | ${config.services.samba.package}/bin/smbpasswd -a -s felixmxr
    '';
  };
}
