{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    sayori = {
      url = "github:upiscium/SAYORI";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs:
    let
      mkNixosSystem = (import ../utils.nix { inherit inputs; }).mkNixosSystem;
    in
    {
      # No homeConfigurations: nobody works on this host.
      nixosConfigurations.host = mkNixosSystem {
        system = "x86_64-linux";
        hostname = "sayori";
        username = "upiscium";
        modules = [
          ./host
        ];
      };
    };
}
