{modulesPath, ...}: {
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ../system/common.nix
    ../system/machine-secrets.nix
    ../system/signed-updates.nix
    ../system/vm-disk.nix
    ../system/tailscale.nix
  ];

  nixpkgs.hostPlatform = "x86_64-linux";

  services.qemuGuest.enable = true;

  services.openssh.hostKeys = [
    {
      type = "mldsa44-ed25519";
      path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
    }
  ];

  security.sudo.wheelNeedsPassword = false;
}
