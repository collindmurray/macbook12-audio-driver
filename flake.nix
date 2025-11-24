{
  description = "MacBook 12\" Audio Driver for NixOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      supportedSystems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
      pkgsFor = nixpkgs.legacyPackages;
    in
    {
      packages = forAllSystems (system:
        let
          pkgs = pkgsFor.${system};
        in
        {
          macbook12-audio = pkgs.callPackage ./default.nix {
            kernel = pkgs.linuxPackages.kernel;
          };
        }
      );

      nixosModules.default = import ./nixos-module.nix;
    };
}

