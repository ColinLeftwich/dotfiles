{inputs, ...}: {
  imports = [
    inputs.home-manager.nixosModules.default
    inputs.sops-nix.nixosModules.sops

    ./hardware-configuration.nix

    ../../modules/nixos/base.nix
    ../../modules/nixos/hardware.nix
    ../../modules/nixos/desktop.nix
    ../../modules/nixos/kde.nix
    ../../modules/nixos/virtualization.nix
    ../../modules/nixos/node-exporter.nix
    ../../modules/nixos/alloy.nix
    ../../modules/nixos/auto-upgrade.nix
    ../../modules/nixos/exfat.nix

    ../../services/restic.nix
    ../../services/tailscale.nix
  ];

  # Bootloader (EFI)
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  boot.kernel.sysctl = {
    "kernel.yama.ptrace_scope" = 0;
  };

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    users.colin = {
      imports = [
        ../../modules/home-manager/base.nix
        ../../modules/home-manager/packages.nix
        ../../modules/home-manager/kde.nix
        ../../modules/home-manager/shells.nix
        ../../modules/home-manager/alacritty.nix
        ../../modules/home-manager/zeditor.nix
        ../../modules/home-manager/git.nix
        ../../modules/home-manager/auto-upgrade-warning.nix
        ../../modules/home-manager/obs.nix
      ];
    };
  };

  networking.hostName = "workstation";

  # T3 Code server (`t3 up`, T3CODE_LAN=true) so the phone app can connect over the LAN.
  # TODO(fix later): this opens 3773 on every interface. Since tailscale is already
  # enabled here, prefer reaching T3 over the tailnet instead, e.g.
  #   networking.firewall.interfaces."tailscale0".allowedTCPPorts = [ 3773 ];
  # or `t3 up --tailscale-serve`, and then drop this global rule.
  # Related: programs.nix-ld in modules/nixos/base.nix exists only because `t3 up`
  # downloads a prebuilt runtime; remove it if nixpkgs' t3code stops doing that.
  networking.firewall.allowedTCPPorts = [3773];

  # Builds the Pi's aarch64 SD image here through emulation (QEMU).
  boot.binfmt.emulatedSystems = ["aarch64-linux"];
}
