{ lib, ... }:

# DocuSeal (https://www.docuseal.com): self-hosted document signing
# (https://docuseal.ethren.top, nginx host + tile from catalog.nix). The first visit shows a
# setup page where you create the admin account; set the public URL and e-mail (SMTP) in the
# settings afterwards so that signing links and mails use the right address.
#
#   /mnt/cache/lib/docuseal   database, uploaded and signed documents, secret key
#                             (cache tier, in the nightly backup), bind-mounted over the
#                             module's fixed /var/lib/docuseal
#
# The module runs it as a DynamicUser, which cannot own folders outside /var/lib, so a fixed
# docuseal user is used instead (same approach as Gatus and Pinchflat).
# No login besides the DocuSeal accounts. Do NOT expose it without Cloudflare Access.
{
  services.docuseal = {
    enable = true;
    host = "127.0.0.1";                                # only nginx can reach it
    port = 8102;                                       # 3000 is taken by OpenSpeedTest
    # The module passes SECRET_KEY_BASE through a relative EnvironmentFile that systemd ignores
    # ("path is not absolute"), so the key comes from an absolute root-only env file instead
    # (one line: SECRET_KEY_BASE=<128 hex characters>). It is NOT in this repo.
    extraEnvFiles = [ "/mnt/cache/lib/secrets/docuseal.env" ];
  };

  users.users.docuseal = {
    isSystemUser = true;
    group = "docuseal";
  };
  users.groups.docuseal = { };

  fileSystems."/var/lib/docuseal" = {
    device = "/mnt/cache/lib/docuseal";
    fsType = "none";
    options = [ "bind" ];
  };
  systemd.tmpfiles.rules = [ "d /mnt/cache/lib/docuseal 0750 docuseal docuseal -" ];

  systemd.services.docuseal = {
    unitConfig.RequiresMountsFor = [ "/var/lib/docuseal" ];
    serviceConfig = {
      DynamicUser = lib.mkForce false;
      User = "docuseal";
      Group = "docuseal";
      StateDirectory = lib.mkForce null;
      ReadWritePaths = [ "/var/lib/docuseal" ];
    };
  };
}
