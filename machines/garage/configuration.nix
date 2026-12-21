# Garage: S3 storage for every backup in the homelab.
{...}: {
  imports = [
    ../../modules/nixos/vm-base.nix
    ../../services/garage.nix
  ];

  networking.hostName = "garage";
  system.stateVersion = "26.11";
  nixpkgs.hostPlatform = "x86_64-linux";
}
