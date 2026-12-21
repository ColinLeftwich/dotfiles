# Paperless-ngx: scanned paper documents.
{...}: {
  imports = [
    ../../modules/nixos/vm-base.nix
    ../../modules/nixos/backup.nix
    ../../services/paperless.nix
  ];

  networking.hostName = "paperless";
  system.stateVersion = "26.11";
  nixpkgs.hostPlatform = "x86_64-linux";
}
