{
  description = "TotK Recomp, built from your own game files";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      inherit (nixpkgs.legacyPackages.${system}) callPackage;
    in
    {
      packages.${system} = {
        default = callPackage ./package.nix { };
        capture = callPackage ./capture { };
      };
    };
}
