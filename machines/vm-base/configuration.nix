# The base image every VM starts from. Built by CI as a qcow2
# (system.build.image) and imported into Proxmox by OpenTofu.
{...}: {
  imports = [../../modules/nixos/vm-base.nix];

  networking.hostName = "nixos-vm";
  system.stateVersion = "26.11";
  nixpkgs.hostPlatform = "x86_64-linux";
}
