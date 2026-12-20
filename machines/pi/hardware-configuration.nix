# DRAFT, not wired into flake.nix. Notes are in the docs repo (explorations/pi5-controller.md).
#
# Raspberry Pi 5 hardware and disk layout.
# Boot chain: EEPROM -> firmware on the microSD -> U-Boot -> extlinux.conf on the
# microSD -> Linux, which mounts root from the SSD on USB. U-Boot can't read USB
# on the Pi 5, so the kernels must stay on the microSD.
#
# Disk layout (labels):
#   microSD  FIRMWARE  vfat  firmware, U-Boot, config.txt (written once, by the image)
#   microSD  PI_BOOT   ext4  /boot: extlinux.conf, kernels, initrds
#   SSD      PI_ROOT   ext4  /  (the whole system)
{
  inputs,
  modulesPath,
  pkgs,
  ...
}: {
  imports = [
    # Board profile: device tree filter, Pi 5 initrd modules, config.txt, firmware files.
    inputs.nixos-hardware.nixosModules.raspberry-pi-5 # to verify: needs the nixos-hardware flake input
    # Builds the image (system.build.sdImage) and adds the FIRMWARE partition.
    (modulesPath + "/installer/sd-card/sd-image-aarch64.nix") # to verify: works together with the nixos-hardware profile
  ];

  nixpkgs.hostPlatform = "aarch64-linux";

  # Mainline kernel instead of the profile's Raspberry Pi kernel: it's in
  # cache.nixos.org, so nothing big gets compiled. Mainline has the Pi 5's USB
  # and Ethernet since 6.18, the current long-term kernel. (The latest kernel,
  # 7.3, breaks the ZFS module that the image's base profile pulls in.)
  boot.kernelPackages = pkgs.linuxPackages; # to verify: boots this Pi 5 (C1 or D0 chip) and sees the SSD on USB

  # The Pi 5's USB ports sit on the RP1 chip; the initrd needs them to find root.
  boot.initrd.availableKernelModules = [
    "dwc3" # to verify: module name, and that it isn't built in
    "xhci-plat-hcd" # to verify: module name
    "uas"
    "usb-storage"
    "sd_mod"
  ];

  # Firmware loads U-Boot, which reads extlinux.conf from the microSD.
  hardware.raspberry-pi.firmware.uboot.enable = true; # to verify: copies u-boot.bin and sets kernel= in config.txt
  # The profile hands Linux the firmware's Raspberry Pi device tree, written for
  # the Raspberry Pi kernel. A mainline kernel wants its own, so U-Boot loads it.
  boot.loader.generic-extlinux-compatible.useGenerationDeviceTree = true; # to verify: USB and Ethernet work with it

  # The image is written to the SSD, so its root partition carries the SSD's label.
  sdImage.rootVolumeLabel = "PI_ROOT"; # to verify: whole bootstrap, see the exploration doc

  # sd-image already mounts / from the label above. /boot comes from the microSD.
  fileSystems."/boot" = {
    device = "/dev/disk/by-label/PI_BOOT"; # to verify: U-Boot finds /extlinux/extlinux.conf on it
    fsType = "ext4";
  };

  # Keep the small /boot on the microSD from filling up.
  boot.loader.generic-extlinux-compatible.configurationLimit = 5;
}
