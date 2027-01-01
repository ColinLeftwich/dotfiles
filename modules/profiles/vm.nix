{modulesPath, ...}: {
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ../system/common.nix
    ../system/signed-updates.nix
    ../system/vm-disk.nix
    ../system/tailscale.nix
  ];

  nixpkgs.hostPlatform = "x86_64-linux";

  services.qemuGuest.enable = true;

  security.sudo.wheelNeedsPassword = false;
}
