{ config, lib, pkgs, ... }:

let
  # The three data HDDs by model + serial, which never change. The kernel's
  # /dev/sdX letters do change between boots (sdc and sdd swapped once), so
  # nothing below may refer to them. (Filesystems are mounted by label.)
  drives = {
    data1  = "/dev/disk/by-id/ata-ST8000NE001-2M7101_WSD9M08X";
    data2  = "/dev/disk/by-id/ata-WDC_WD80EDBZ-11B0ZA0_VYHLN22R";
    parity = "/dev/disk/by-id/ata-WDC_WD80EDAZ-11TA3A0_VGJ4TUDG";
  };
in
{
  environment.systemPackages = with pkgs; [
    mergerfs
    hdparm
  ];

  fileSystems."/mnt/data/data1" = {
    device = "/dev/disk/by-label/data1";
    fsType = "btrfs";
    options = [ "subvol=data" ];
  };
  fileSystems."/mnt/data/data2" = {
    device = "/dev/disk/by-label/data2";
    fsType = "btrfs";
    options = [ "subvol=data" ];
  };

  fileSystems."/mnt/content/data1" = {
    device = "/dev/disk/by-label/data1";
    fsType = "btrfs";
    options = [ "subvol=/content" ];
  };
  fileSystems."/mnt/content/data2" = {
    device = "/dev/disk/by-label/data2";
    fsType = "btrfs";
    options = [ "subvol=/content" ];
  };

  fileSystems."/mnt/parity/parity1" = {
    device = "/dev/disk/by-label/parity1";
    fsType = "ext4";
  };

  fileSystems."/mnt/cache" = {
    device = "/dev/disk/by-label/nvmecache";
    fsType = "btrfs";
  };

  fileSystems."/mnt/oldcache" = {
    device = "/dev/disk/by-label/cache";
    fsType = "btrfs";
  };
  fileSystems."/mnt/olddrive" = {
    device = "/dev/disk/by-uuid/f1b4ee78-b80f-48b3-8d78-d9605e7d88c3";
    fsType = "ext4";
  };


  fileSystems."/mnt/pool" = {
    device = "/mnt/data/data1:/mnt/data/data2";
    fsType = "fuse.mergerfs";

    options = [
      "category.create=epff"   # new files go where the parent folder already exists (branch order breaks ties)
      "cache.files=off"
      "dropcacheonclose=true"
      "defaults"
      "allow_other"
      "moveonenospc=1"
      "use_ino"
      "minfreespace=50G"
    ];
  };

  fileSystems."/mnt/storage" = {
    device = "/mnt/cache:/mnt/pool";
    fsType = "fuse.mergerfs";

    options = [
      "category.create=ff"
      "cache.files=partial"
      "dropcacheonclose=true"
      "defaults"
      "allow_other"
      "moveonenospc=1"
      "use_ino"
      "minfreespace=100G"
    ];
  };

  systemd.services.hdd-spindown = {
    description = "Configure HDD spindown";
    wantedBy = [ "multi-user.target" ];
    after = [ "local-fs.target" ];

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };

    script = ''
      ${lib.concatMapStringsSep "\n" (d: "${pkgs.hdparm}/bin/hdparm -S 60 ${d}") (lib.attrValues drives)}
    '';
  };

  # hd-idle: spins a drive down after 5 minutes without I/O, judged from /proc/diskstats. The old
  # server used it too. The drives' own 5-minute timer (hdd-spindown above) did not reliably
  # put them to sleep (sdb never slept for a whole day), and this also works when the drive
  # only reports one of the idle_A/B/C levels. -s 1 resolves the by-id names to /dev/sdX at
  # start, -c ata sends the ATA STANDBY command, -i 0 = never for every other disk.
  systemd.services.hd-idle = {
    description = "Spin down idle HDDs (hd-idle)";
    wantedBy = [ "multi-user.target" ];
    after = [ "local-fs.target" ];
    serviceConfig = {
      ExecStart = "${pkgs.hd-idle}/bin/hd-idle -s 1 -c ata -i 0 "
        + lib.concatMapStringsSep " " (d: "-a ${d} -i 300") (lib.attrValues drives);
      Restart = "on-failure";
    };
  };

  services.smartd = {
    enable = true;
    autodetect = false;
    devices = [
      { device = drives.data1;  options = "-a -o on -S on -n standby,q"; }
      { device = drives.data2;  options = "-a -o on -S on -n standby,q"; }
      { device = drives.parity; options = "-a -o on -S on -n standby,q"; }
    ];
    notifications = {
      mail = {
        enable = true;
        mailer = "${pkgs.msmtp}/bin/msmtp";
        sender = "smartd@nix-server";
        recipient = "felix@ethren.eu";  # doesn't need to be real — smtp_to_telegram just forwards whatever hits :25
      };
      #test = true;  # sends one test notification at smartd startup — remove once confirmed working
    };
  };

  # Self-tests are started by these timers instead of smartd's own -s
  # schedule. smartd skips checks (and with them the scheduled test) while a
  # drive is in standby (-n standby); issuing the test from a service wakes
  # the drive, so the tests always run. A test that is already running is
  # left alone, because starting a new one would abort it.
  systemd.services."smart-selftest@" = {
    description = "Start a SMART %i self-test on the data HDDs";
    serviceConfig.Type = "oneshot";
    script = ''
      for d in ${lib.concatStringsSep " " (lib.attrValues drives)}; do
        if ${pkgs.smartmontools}/bin/smartctl -c $d | ${pkgs.gnugrep}/bin/grep -qi "in progress"; then
          echo "$d: a self-test is already running, skipping"
          continue
        fi
        ${pkgs.smartmontools}/bin/smartctl -t "$1" $d || true
      done
    '';
    scriptArgs = "%i";
  };

  # short test every night after the nightly-cache job (03:00)
  systemd.timers.smart-selftest-short = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*-*-* 03:30:00";
      Persistent = true;
      Unit = "smart-selftest@short.service";
    };
  };

  # long (full surface) test on the 1st of every month
  systemd.timers.smart-selftest-long = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnCalendar = "*-*-01 04:00:00";
      Persistent = true;
      Unit = "smart-selftest@long.service";
    };
  };

}
