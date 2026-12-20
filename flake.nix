{
  description = "Nixos config flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    # Servers and VMs use stable (deployment-and-ci: one flake, channels).
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.11";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager-stable = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs-stable";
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
    nixpkgs-stable,
    ...
  } @ inputs: let
    # Desktop and laptop use nixpkgs (unstable); servers and VMs nixpkgs-stable.
    mkNixOSConfig = nixpkgs: path:
      nixpkgs.lib.nixosSystem {
        specialArgs = {inherit inputs;};
        modules = [path];
      };
  in {
    checks.x86_64-linux = {
      vm-base = import ./tests/vm-base.nix {
        pkgs = nixpkgs-stable.legacyPackages.x86_64-linux;
      };
      # The service template (docs/patterns.md) must build on the VM base.
      service-template =
        (mkNixOSConfig nixpkgs-stable {
          imports = [./machines/vm-base/configuration.nix ./templates/service.nix];
        })
        .config
        .system
        .build
        .toplevel;
    };

    nixosConfigurations = {
      workstation = mkNixOSConfig nixpkgs ./machines/workstation/configuration.nix;
      vm-base = mkNixOSConfig nixpkgs-stable ./machines/vm-base/configuration.nix;
      installer = mkNixOSConfig nixpkgs-stable ./machines/installer/configuration.nix;
    };
  };
}
