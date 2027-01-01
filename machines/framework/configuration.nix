{pkgs, ...}: {
  imports = [
    ./hardware-configuration.nix
    ../../modules/profiles/personal.nix
    ../../modules/system/gnome.nix
  ];

  networking.hostName = "framework";

  services.fwupd.enable = true;

  users.users.colin.packages = with pkgs; [
    anki-bin
    kdePackages.filelight
    kdePackages.kate
    proton-vpn
  ];

  system.stateVersion = "25.05";
}
