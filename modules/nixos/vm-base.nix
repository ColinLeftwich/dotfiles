# Shared base for every homelab VM (stable channel). Kept minimal: each later
# issue adds one piece (Tailscale join, sops, comin, monitoring) here.
# A VM starts empty, boots the installer ISO, and nixos-anywhere installs it.
{
  inputs,
  modulesPath,
  ...
}: {
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    inputs.disko.nixosModules.disko
    ./comin.nix
  ];

  # Disk layout, applied by nixos-anywhere at install: the VM's one disk
  # (virtio0 in OpenTofu), GPT with a BIOS boot partition for GRUB, and the
  # rest ext4. Legacy BIOS: Proxmox's default (SeaBIOS), so no EFI disk.
  # disko also sets GRUB's install device from the BIOS boot partition.
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/vda";
    content = {
      type = "gpt";
      partitions = {
        bios = {
          size = "1M";
          type = "EF02";
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };

  services.qemuGuest.enable = true;

  # systemd checks in with the VM's watchdog (QEMU's i6300esb, set to reset in
  # OpenTofu); a guest frozen for this long is reset.
  systemd.settings.Manager.RuntimeWatchdogSec = "30s";

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
    settings.KbdInteractiveAuthentication = false;
    settings.PermitRootLogin = "no";
    # One host key, hybrid post-quantum, put in place by provision; no RSA or
    # ed25519 host keys.
    hostKeys = [
      {
        type = "mldsa44-ed25519";
        path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
      }
    ];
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

  # Metrics for Prometheus on the monitoring VM (monitoring-and-recovery D2),
  # including failed systemd units. Reachable over Tailscale only.
  services.prometheus.exporters.node = {
    enable = true;
    enabledCollectors = ["systemd"];
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [9100];
}
