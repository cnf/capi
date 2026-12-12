{
  description = "Local web application routing through Caddy";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs = { self, nixpkgs, ... }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
    in
    {
      packages = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
          capi = pkgs.callPackage ./package/capi.nix { };
        in
        {
          default = capi;
          inherit capi;
        });

      nixosModules.default = import ./modules/nixos.nix;
      homeManagerModules.default = import ./modules/home-manager.nix;

      checks = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
        in
        {
          capi = self.packages.${system}.default;
          shell-syntax = pkgs.runCommand "capi-shell-syntax" { nativeBuildInputs = [ pkgs.bash ]; } ''
            bash -n ${./package/capi.sh}
            touch "$out"
          '';
        });
    };
}
