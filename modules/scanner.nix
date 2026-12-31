{ lib, ... }:

# Scan page for the Epson ET-4950 (https://scan.ethren.top, nginx host + tile from catalog.nix).
#
# The printer has no "scan to network folder", but it speaks eSCL/AirScan. sane's built-in
# escl backend finds it through Avahi (_uscan._tcp), scanservjs gives a web UI on top of it
# (flatbed, 25-sheet duplex feeder, PDF output), and every finished scan is copied into
# Paperless' consume folder (/mnt/cache/lib/paperless/consume), where Paperless imports and
# OCRs it.
#
# The scanner is addressed by its mDNS name (epson4950.local), not by the IP address Avahi
# reports, so a new DHCP lease does not break scanning.
#
# No login of its own: LAN + Cloudflare Access only.
{
  # lets programs on this server (scanimage) resolve *.local names
  services.avahi.nssmdns4 = true;

  services.scanservjs = {
    enable = true;
    settings = {
      host = "127.0.0.1";                  # only nginx can reach it
      port = 8101;
    };
    # replace the discovered IP address in the device id with the mDNS name
    extraDevicesConfig = ''
      devices.forEach(d => {
        d.id = d.id.replace(/^(escl:https?:\/\/)[^:\/]+/, '$1epson4950.local');
      });
    '';
    runAfterScan = ''
      // hand every finished scan to Paperless
      const fs = require('fs');
      fs.copyFileSync(fileInfo.fullname, '/mnt/cache/lib/paperless/consume/' + fileInfo.name);
    '';
  };

  # scanservjs writes into the consume folder: group-writable for the paperless group
  # (the owner stays paperless, which removes the files after importing them)
  users.users.scanservjs.extraGroups = [ "paperless" ];
  systemd.tmpfiles.settings."10-paperless"."/mnt/cache/lib/paperless/consume".d =
    lib.mkForce { user = "paperless"; group = "paperless"; mode = "0770"; };
}
