{
  description = "DAWO Sextant infrastructure: console (fonteyn-1), Kanidm (fonteyn-2), Pi 5 imaging station";

  nixConfig = {
    extra-substituters = [ "https://nixos-raspberrypi.cachix.org" ];
    extra-trusted-public-keys = [
      "nixos-raspberrypi.cachix.org-1:4iMO9LXa8BqhU+Rpg6LQKiGa2lsNh/j2oiYLNOQ5sPI="
    ];
  };

  inputs = {
    sextant.url = "git+https://codeberg.org/DAWO/DAWO-Sextant?ref=refs/tags/v0.95.1";
    # Sextant's own pin, so its modules run on the nixpkgs they are tested on.
    nixpkgs.follows = "sextant/nixpkgs";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Pi 5 kernel/firmware; keeps its own nixpkgs so its binary cache hits.
    nixos-raspberrypi.url = "github:nvmd/nixos-raspberrypi/main";
  };

  outputs =
    { self, nixpkgs, nixos-raspberrypi, ... }@inputs:
    let
      host =
        module:
        nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = inputs;
          modules = [
            inputs.disko.nixosModules.disko
            ./hetzner.nix
            module
          ];
        };
    in
    {
      nixosConfigurations = {
        fonteyn-1 = host ./fonteyn-1.nix;
        fonteyn-2 = host ./fonteyn-2.nix;
        station = nixos-raspberrypi.lib.nixosSystem {
          specialArgs = inputs;
          modules = with nixos-raspberrypi.nixosModules; [
            raspberry-pi-5.base
            sd-image
            ./station.nix
          ];
        };
      };
      packages.x86_64-linux.stationImage = self.nixosConfigurations.station.config.system.build.sdImage;
    };
}
