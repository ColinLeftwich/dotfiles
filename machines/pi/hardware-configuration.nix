# Raspberry Pi 5 hardware and disk layout: microSD only.
# Boot chain: EEPROM -> firmware on the microSD -> U-Boot -> extlinux.conf ->
# Linux, all from the card.
#
# The stock NixOS SD image layout (labels):
#   FIRMWARE  vfat  firmware, U-Boot, config.txt (written once, by the image)
#   NIXOS_SD  ext4  /  (the whole system, /boot included); grown to the
#                   whole card at first boot
{
  inputs,
  modulesPath,
  pkgs,
  ...
}: {
  imports = [
    # Board profile: device tree filter, Pi 5 initrd modules, config.txt, firmware files.
    inputs.nixos-hardware.nixosModules.raspberry-pi-5
    # Builds the image (system.build.sdImage) with its FIRMWARE partition.
    (modulesPath + "/installer/sd-card/sd-image-aarch64.nix")
  ];

  nixpkgs.hostPlatform = "aarch64-linux";

  # Mainline LTS kernel instead of the profile's Raspberry Pi kernel: it's in
  # cache.nixos.org, so nothing big gets compiled. Mainline has the Pi 5's
  # Ethernet and USB since 6.18.
  boot.kernelPackages = pkgs.linuxPackages;

  # Firmware loads U-Boot, which reads extlinux.conf.
  hardware.raspberry-pi.firmware.uboot.enable = true;
  # The profile hands Linux the firmware's Raspberry Pi device tree, written for
  # the Raspberry Pi kernel. A mainline kernel wants its own, so U-Boot loads it.
  boot.loader.generic-extlinux-compatible.useGenerationDeviceTree = true;

  # Keep /boot from filling up.
  boot.loader.generic-extlinux-compatible.configurationLimit = 5;
}
