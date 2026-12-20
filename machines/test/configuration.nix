# The throwaway VM for testing (OpenTofu VM 900). Installed like every
# machine: it boots the installer ISO, then nixos-anywhere installs .#test.
{...}: {
  imports = [../../modules/nixos/vm-base.nix];

  networking.hostName = "test";
  system.stateVersion = "26.11";
  nixpkgs.hostPlatform = "x86_64-linux";
}
