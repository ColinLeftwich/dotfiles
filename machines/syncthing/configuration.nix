# Syncthing: the always-on peer for documents and notes.
{...}: {
  imports = [
    ../../modules/nixos/vm-base.nix
    ../../modules/nixos/backup.nix
    ../../services/syncthing.nix
  ];

  networking.hostName = "syncthing";
  system.stateVersion = "26.11";
  nixpkgs.hostPlatform = "x86_64-linux";
}
