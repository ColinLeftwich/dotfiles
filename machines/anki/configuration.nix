# Anki sync server: flashcard decks.
{...}: {
  imports = [
    ../../modules/nixos/vm-base.nix
    ../../modules/nixos/backup.nix
    ../../services/anki.nix
  ];

  networking.hostName = "anki";
  system.stateVersion = "26.11";
  nixpkgs.hostPlatform = "x86_64-linux";
}
