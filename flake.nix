{
  description = "Home server";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";   # only used for Immich 4.x
    snapraid-btrfs = {
      url = "github:D34DC3N73R/snapraid-btrfs";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, ... } @ inputs: {
    nixosConfigurations.nix-server = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";

      specialArgs = {
        inherit inputs;
      };

      modules = [
        ./hosts/nix-server
        #{ nixpkgs.overlays = [ (import ./overlays/plex.nix) ]; }
      ];
    };
  };
}
