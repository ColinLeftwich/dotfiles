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

    # Partitions a machine's disk when nixos-anywhere installs it.
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs-stable";
    };

    # Raspberry Pi 5 board profile (only the pi uses it).
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs-stable";
    };

    # Servers and VMs pull their config from main and switch to it.
    comin = {
      url = "github:nlewo/comin";
      inputs.nixpkgs.follows = "nixpkgs-stable";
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
    checks.x86_64-linux =
      import ./tests/services.nix {
        inherit inputs;
        pkgs = nixpkgs-stable.legacyPackages.x86_64-linux;
      }
      // {
        vm-base = import ./tests/vm-base.nix {
          inherit inputs;
          pkgs = nixpkgs-stable.legacyPackages.x86_64-linux;
        };
        sops-pq = import ./tests/sops-pq.nix {
          inherit inputs;
          pkgs = nixpkgs-stable.legacyPackages.x86_64-linux;
        };
        comin-signed = import ./tests/comin-signed.nix {
          inherit inputs;
          pkgs = nixpkgs-stable.legacyPackages.x86_64-linux;
        };
        garage = import ./tests/garage.nix {
          inherit inputs;
          pkgs = nixpkgs-stable.legacyPackages.x86_64-linux;
        };
        monitoring = import ./tests/monitoring.nix {
          inherit inputs;
          pkgs = nixpkgs-stable.legacyPackages.x86_64-linux;
        };
        paperless = import ./tests/paperless.nix {
          inherit inputs;
          pkgs = nixpkgs-stable.legacyPackages.x86_64-linux;
        };
        # The service template must build on the VM base.
        service-template =
          (mkNixOSConfig nixpkgs-stable {
            imports = [./machines/test/configuration.nix ./modules/nixos/backup.nix ./templates/service.nix];
          })
        .config
        .system
        .build
        .toplevel;
      };

    # `nix run .#provision -- <machine> --host <address>` (scripts/provision.sh).
    packages.x86_64-linux.provision = let
      pkgs = nixpkgs-stable.legacyPackages.x86_64-linux;
    in
      pkgs.writeShellApplication {
        name = "provision";
        runtimeInputs = with pkgs; [openssh age sops git gh curl jq nixos-anywhere];
        text = builtins.readFile ./scripts/provision.sh;
      };

    nixosConfigurations = {
      workstation = mkNixOSConfig nixpkgs ./machines/workstation/configuration.nix;
      test = mkNixOSConfig nixpkgs-stable ./machines/test/configuration.nix;
      installer = mkNixOSConfig nixpkgs-stable ./machines/installer/configuration.nix;
      garage = mkNixOSConfig nixpkgs-stable ./machines/garage/configuration.nix;
      monitoring = mkNixOSConfig nixpkgs-stable ./machines/monitoring/configuration.nix;
      paperless = mkNixOSConfig nixpkgs-stable ./machines/paperless/configuration.nix;
      anki = mkNixOSConfig nixpkgs-stable ./machines/anki/configuration.nix;
      calibre-web = mkNixOSConfig nixpkgs-stable ./machines/calibre-web/configuration.nix;
      syncthing = mkNixOSConfig nixpkgs-stable ./machines/syncthing/configuration.nix;
      immich = mkNixOSConfig nixpkgs-stable ./machines/immich/configuration.nix;
      # aarch64: built on the desktop through emulation, not in CI.
      pi = mkNixOSConfig nixpkgs-stable ./machines/pi/configuration.nix;
    };
  };
}
