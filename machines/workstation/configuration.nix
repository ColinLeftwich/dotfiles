{pkgs, ...}: {
  imports = [
    ./hardware-configuration.nix
    ../../modules/profiles/personal.nix
    ../../modules/system/kde.nix
    ../../modules/system/nvidia.nix
    ../../modules/system/phones.nix
    ../../modules/system/auto-upgrade.nix
    ../../modules/system/backup-documents.nix
  ];

  home-manager.users.colin.imports = [
    ../../modules/home/kde.nix
    ../../modules/home/obs.nix
  ];

  networking.hostName = "workstation";

  users.users.colin.packages = with pkgs; [
    bitwarden-cli
    claude-desktop-fhs
    fastfetch
    kicad
    opencode
    opencode-desktop
    railway
    t3code
    thunderbird
  ];

  # T3 Code, for the phone app. TODO: open this on tailscale0 only.
  networking.firewall.allowedTCPPorts = [3773];

  # Builds the Pi's aarch64 SD image here through emulation (QEMU).
  boot.binfmt.emulatedSystems = ["aarch64-linux"];
}
