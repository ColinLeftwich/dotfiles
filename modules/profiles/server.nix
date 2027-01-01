{modulesPath, ...}: {
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ../system/common.nix
    ../system/server-disk.nix
    ../system/tailscale.nix
  ];

  nixpkgs.hostPlatform = "x86_64-linux";

  services.qemuGuest.enable = true;

  security.sudo.wheelNeedsPassword = false;
}
