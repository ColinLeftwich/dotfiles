{pkgs, ...}: {
  imports = [
    ./hardware-configuration.nix
    ../personal.nix
    ../../modules/system/gnome.nix
  ];

  networking.hostName = "framework";

  services.fwupd.enable = true;

  users.users.colin.packages = with pkgs; [
    anki-bin
    discord
    kdePackages.filelight
    kdePackages.kate
    proton-vpn
  ];
}
