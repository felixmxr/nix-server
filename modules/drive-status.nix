{ pkgs, lib, ... }:

# Power state of the three HDDs for the dashboard ("Drive power" tile in ingress.nix).
# smartctl -n standby -i asks the drive for its power mode WITHOUT waking it, so checking
# every 30 s does not keep a sleeping drive awake. The result is written as JSON keyed by ROLE
# (data1, data2, parity; found through the stable by-id names) and shows the kernel device name
# it currently has, because the letters (sdb, sdc, sdd) can change after a reboot. Served on
# 127.0.0.1:8095 for Homepage's customapi widget.
let
  # same by-id names as in storage.nix
  drives = {
    data1 = "ata-ST8000NE001-2M7101_WSD9M08X";
    data2 = "ata-WDC_WD80EDBZ-11B0ZA0_VYHLN22R";
    parity = "ata-WDC_WD80EDAZ-11TA3A0_VGJ4TUDG";
  };

  script = pkgs.writeShellScript "drive-status" ''
    export PATH=${lib.makeBinPath [ pkgs.smartmontools pkgs.coreutils pkgs.gnugrep ]}
    out=/run/drive-status/drives.json
    json=""
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (role: id: ''
      dev=$(readlink -f /dev/disk/by-id/${id}) || dev=""
      if [ -b "$dev" ]; then
        name=$(basename "$dev")
        if smartctl -n standby -i "$dev" 2>&1 | grep -q "STANDBY"; then s="Asleep"; else s="Awake"; fi
        json="$json\"${role}\":\"$name $s\","
      else
        json="$json\"${role}\":\"missing\","
      fi
    '') drives)}
    printf '{%s"updated":"%s"}\n' "$json" "$(date +%T)" > "$out.tmp"
    mv "$out.tmp" "$out"
  '';
in
{
  systemd.services.drive-status = {
    description = "Write the HDD power states for the dashboard";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = script;
      RuntimeDirectory = "drive-status";
      RuntimeDirectoryPreserve = "yes";
      RuntimeDirectoryMode = "0755";
    };
  };

  systemd.timers.drive-status = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "20s";
      OnUnitActiveSec = "30s";
      AccuracySec = "5s";
    };
  };

  # only reachable from this machine; Homepage fetches it server-side
  services.nginx.virtualHosts."drive-status" = {
    listen = [ { addr = "127.0.0.1"; port = 8095; } ];
    locations."/" = {
      root = "/run/drive-status";
      extraConfig = ''
        default_type application/json;
        add_header Cache-Control "no-store" always;
      '';
    };
  };
}
