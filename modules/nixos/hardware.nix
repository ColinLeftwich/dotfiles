{pkgs, ...}: {
  hardware.bluetooth.enable = true;
  hardware.graphics.enable = true;
  services.xserver.videoDrivers = ["nvidia"];
  hardware.nvidia.modesetting.enable = true;
  hardware.nvidia.open = false;
  hardware.nvidia.nvidiaSettings = true;

  # iOS device support: daemon plus the udev rules that give wheel users
  # write access to the phone's USB node.
  services.usbmuxd.enable = true;

  # Android device support. No adbusers group or udev rules needed:
  # systemd >= 258 applies uaccess ACLs to the device node automatically.
  environment.systemPackages = with pkgs; [
    libimobiledevice
    android-tools
  ];
}
