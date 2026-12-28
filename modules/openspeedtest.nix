{ ... }:

# OpenSpeedTest (https://openspeedtest.com): browser speed test against this
# server. There is no NixOS module, so it runs as a container (podman), bound
# to localhost only; nginx serves it as speedtest.<domain> (see ingress.nix).
{
  virtualisation.oci-containers.containers.openspeedtest = {
    image = "docker.io/openspeedtest/latest:latest";
    autoStart = true;
    ports = [ "127.0.0.1:3000:3000" ];
  };
}
