# Immich: photos.
{...}: {
  imports = [
    ../../modules/nixos/vm-base.nix
    ../../modules/nixos/backup.nix
    ../../services/immich.nix
  ];

  networking.hostName = "immich";
  system.stateVersion = "26.11";
  nixpkgs.hostPlatform = "x86_64-linux";
}
