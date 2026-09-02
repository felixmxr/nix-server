final: prev: {
  plexmediaserver = prev.plexmediaserver.overrideAttrs (old: rec {
    version = "1.43.3.10896-cb3ebc72d";
    src = final.fetchurl {
      url = "https://downloads.plex.tv/plex-media-server-new/${version}/debian/plexmediaserver_${version}_amd64.deb";
      hash = "sha256-...";
    };
  });
}
