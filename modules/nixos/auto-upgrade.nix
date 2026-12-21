{config, ...}: {
  environment.etc."gitconfig".text = ''
    [safe]
        directory = /home/colin/dotfiles
  '';
  environment.etc."nixos".source = "/home/colin/dotfiles";

  system.autoUpgrade = {
    enable = false; # off for now (Colin, 2026-12-20)
    allowReboot = true;
    dates = "03:00";
    flake = "/etc/nixos#${config.networking.hostName}";
  };
}
