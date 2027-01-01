{
  description = "Nixos config flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    claude-desktop = {
      url = "github:aaddrick/claude-desktop-debian";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    self,
    nixpkgs,
    ...
  } @ inputs: let
    mkNixOSConfig = path:
      nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs;};
        modules = [path];
      };
    pkgs = nixpkgs.legacyPackages.x86_64-linux;
  in {
    nixosConfigurations = {
      workstation = mkNixOSConfig ./machines/workstation/configuration.nix;
      framework = mkNixOSConfig ./machines/framework/configuration.nix;
    };

    checks.x86_64-linux = {
      formatting = pkgs.runCommand "formatting" {} ''
        ${pkgs.alejandra}/bin/alejandra --check ${self}
        touch $out
      '';

      unused-code = pkgs.runCommand "unused-code" {} ''
        cd ${self}
        ${pkgs.deadnix}/bin/deadnix --fail . --exclude machines/*/hardware-configuration.nix
        touch $out
      '';
    };
  };
}
