# Raspberry Pi 5, running from the microSD card.
{
  inputs,
  modulesPath,
  pkgs,
  ...
}: {
  imports = [
    inputs.nixos-hardware.nixosModules.raspberry-pi-5
    (modulesPath + "/installer/sd-card/sd-image-aarch64.nix")
  ];

  nixpkgs.hostPlatform = "aarch64-linux";

  # The normal kernel instead of the Raspberry Pi one: already built in the
  # NixOS cache, so the Pi never compiles a kernel.
  boot.kernelPackages = pkgs.linuxPackages;

  # The normal kernel needs its own device tree, loaded by U-Boot.
  hardware.raspberry-pi.firmware.uboot.enable = true;
  boot.loader.generic-extlinux-compatible.useGenerationDeviceTree = true;

  boot.loader.generic-extlinux-compatible.configurationLimit = 5;
}
