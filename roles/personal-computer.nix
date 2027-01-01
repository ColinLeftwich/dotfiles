{
  imports = [
    ../system/common.nix
    ../system/boot.nix
    ../system/desktop.nix
    ../system/virtualization.nix
    ../system/exfat.nix
    ../system/tailscale.nix
    ../system/home-manager.nix
  ];

  boot.kernel.sysctl."kernel.yama.ptrace_scope" = 0;
}
