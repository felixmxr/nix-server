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
      # scan drop folder for Paperless (it deletes files once imported)
      paperless-consume = {
        path = "/mnt/cache/lib/paperless/consume";
        browseable = "yes";
        "read only" = "no";
        "valid users" = "felixmxr";
        "force user" = "paperless";
        "force group" = "paperless";
        "create mask" = "0640";
        "directory mask" = "0750";
      };
      # Time Machine backups for the Macs (shared 500 GB limit for all of them)
      timemachine = {
        path = "/mnt/pool/timemachine";   # straight onto the HDD pool: the bundles are not cached on the NVMe (excluded in cache-tier.nix)
        browseable = "yes";
        "read only" = "no";
        "valid users" = "felixmxr";
        "force user" = "felix";           # the existing backups are owned by felix
        "force group" = "users";
        # Apple extensions, only for this share
        "vfs objects" = "catia fruit streams_xattr";
        "fruit:time machine" = "yes";
        "fruit:time machine max size" = "500G";
        "fruit:metadata" = "stream";
        "durable handles" = "yes";
        "kernel oplocks" = "no";
        "kernel share modes" = "no";
        "posix locking" = "no";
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

  # Announce the Samba server and the Time Machine share over mDNS so the
  # Macs find it (System Settings -> Time Machine -> Add Backup Disk).
  services.avahi = {
    enable = true;
    openFirewall = true;                  # UDP 5353 for mDNS
    publish = {
      enable = true;
      userServices = true;
    };
    extraServiceFiles.timemachine = ''
      <?xml version="1.0" standalone='no'?>
      <!DOCTYPE service-group SYSTEM "avahi-service.dtd">
      <service-group>
        <name replace-wildcards="yes">%h</name>
        <service>
          <type>_smb._tcp</type>
          <port>445</port>
        </service>
        <service>
          <type>_adisk._tcp</type>
          <txt-record>sys=waMa=0,adVF=0x100</txt-record>
          <txt-record>dk0=adVN=timemachine,adVF=0x82</txt-record>
        </service>
      </service-group>
    '';
  };
}
