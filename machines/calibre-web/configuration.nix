# Calibre-Web: the e-book library.
{...}: {
  imports = [
    ../../modules/nixos/vm-base.nix
    ../../modules/nixos/backup.nix
    ../../services/calibre-web.nix
  ];

  networking.hostName = "calibre-web";
  system.stateVersion = "26.11";
  nixpkgs.hostPlatform = "x86_64-linux";
}
