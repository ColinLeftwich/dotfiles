# Shared base for every homelab VM (stable channel). Kept minimal: each later
# issue adds one piece (Tailscale join, sops, comin, monitoring) here.
{modulesPath, ...}: {
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    # Disk layout and bootloader for the VM, and its qcow2 image
    # (system.build.image): root on the "nixos" label, grown to fill the disk.
    (modulesPath + "/virtualisation/disk-image.nix")
  ];

  # Legacy BIOS boot: Proxmox's default (SeaBIOS), so OpenTofu needs no EFI disk.
  image.efiSupport = false;

  services.qemuGuest.enable = true;

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
    settings.KbdInteractiveAuthentication = false;
    settings.PermitRootLogin = "no";
  };

  users.users.colin = {
    isNormalUser = true;
    extraGroups = ["wheel"];
    openssh.authorizedKeys.keyFiles = [../../colin.keys];
  };
  # Login is SSH-key only, so there's no password to type for sudo.
  security.sudo.wheelNeedsPassword = false;

  nix.settings.experimental-features = ["nix-command" "flakes"];
  # Flakes only: no nixpkgs channel copy in the image (keeps it small).
  nix.channel.enable = false;
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  time.timeZone = "America/Chicago";
}
