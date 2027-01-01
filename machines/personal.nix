{pkgs, ...}: {
  imports = [
    ../system/common.nix
    ../system/boot.nix
    ../system/desktop.nix
    ../system/development.nix
    ../system/virtualization.nix
    ../system/exfat.nix
    ../system/tailscale.nix
    ../system/home-manager.nix
  ];

  boot.kernel.sysctl."kernel.yama.ptrace_scope" = 0;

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

  fonts.packages = with pkgs; [
    nerd-fonts.meslo-lg
    noto-fonts
    noto-fonts-cjk-sans
    noto-fonts-cjk-serif
    noto-fonts-color-emoji
  ];
}
