{
  description = "Nixos config flake";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.11";

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs-stable";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs-stable";
    };

    comin = {
      url = "github:nlewo/comin/v0.15.0";
      inputs.nixpkgs.follows = "nixpkgs-stable";
    };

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
    nixpkgs-stable,
    ...
  } @ inputs: let
    mkNixOSConfig = channel: path:
      channel.lib.nixosSystem {
        specialArgs = {inherit inputs;};
        modules = [path];
      };
    pkgs = nixpkgs.legacyPackages.x86_64-linux;
  in {
    nixosConfigurations = {
      workstation = mkNixOSConfig nixpkgs ./machines/workstation/configuration.nix;
      framework = mkNixOSConfig nixpkgs ./machines/framework/configuration.nix;
      pi = mkNixOSConfig nixpkgs-stable ./machines/pi/configuration.nix;
      installer = mkNixOSConfig nixpkgs-stable ./machines/installer/configuration.nix;
      test = mkNixOSConfig nixpkgs-stable ./machines/test/configuration.nix;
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

    packages.x86_64-linux = {
      make-master-key = pkgs.writeShellApplication {
        name = "make-master-key";
        runtimeInputs = [pkgs.age pkgs.ncurses];
        text = builtins.readFile ./scripts/make-master-key.sh;
      };
      make-machine-keys = pkgs.writeShellApplication {
        name = "make-machine-keys";
        runtimeInputs = [pkgs.age pkgs.openssh];
        text = builtins.readFile ./scripts/make-machine-keys.sh;
      };
      install-vm = pkgs.writeShellApplication {
        name = "install-vm";
        runtimeInputs = [pkgs.age pkgs.openssh pkgs.nixos-anywhere];
        text = builtins.readFile ./scripts/install-vm.sh;
      };
      create-vm = pkgs.writeShellApplication {
        name = "create-vm";
        runtimeInputs = [
          (pkgs.opentofu.withPlugins (plugins: [plugins.bpg_proxmox]))
          pkgs.jq
          self.packages.x86_64-linux.install-vm
        ];
        text = builtins.readFile ./scripts/create-vm.sh;
      };
      edit-secrets = pkgs.writeShellApplication {
        name = "edit-secrets";
        runtimeInputs = [pkgs.age pkgs.sops];
        text = builtins.readFile ./scripts/edit-secrets.sh;
      };
      test-signed-updates = import ./tests/signed-updates.nix {
        inherit inputs;
        pkgs = nixpkgs-stable.legacyPackages.x86_64-linux;
      };
      test-machine-secrets = import ./tests/machine-secrets.nix {
        inherit inputs;
        pkgs = nixpkgs-stable.legacyPackages.x86_64-linux;
      };
    };
  };
}
