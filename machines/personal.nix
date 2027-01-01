{
  pkgs,
  inputs,
  ...
}: {
  imports = [
    ../modules/system/common.nix
    ../modules/system/boot.nix
    ../modules/system/graphical.nix
    ../modules/system/development.nix
    ../modules/system/virtualization.nix
    ../modules/system/exfat.nix
    ../modules/system/tailscale.nix
    ../modules/system/home-manager.nix
  ];

  nixpkgs.config.allowUnfree = true;
  nixpkgs.overlays = [inputs.claude-desktop.overlays.default];

  networking.networkmanager.enable = true;

  programs.gnupg.agent = {
    enable = true;
    enableSSHSupport = true;
  };

  # Installed system-wide rather than via home-manager: some apps (e.g. Claude
  # Desktop) reset PATH to the system profile before calling xdg-open, so a
  # browser that only lives in the per-user profile can't be launched.
  programs.firefox.enable = true;

  programs.steam = {
    enable = true;
    remotePlay.openFirewall = true;
    dedicatedServer.openFirewall = true;
  };
  hardware.steam-hardware.enable = true;
  hardware.graphics.enable32Bit = true;

  users.users.colin.packages = with pkgs; [
    curl
    eza
    ffmpeg
    fzf
    gnupg
    htop
    libnotify
    mpv
    nettools
    nvtopPackages.nvidia
    obsidian
    pciutils
    popsicle
    ripgrep
    rsync
    signal-desktop
    starship
    tmux
    typst
    ueberzugpp
    whois
    wireshark
    yazi
    zoxide
  ];
}
