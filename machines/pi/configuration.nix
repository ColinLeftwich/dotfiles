# The core: a Raspberry Pi 5 that orchestrates the homelab (deploy controller).
# Stable channel like the other servers. Set up from its SD image, written to
# the microSD; `provision pi --here` then makes its keys.
{pkgs, ...}: {
  imports = [
    ./hardware-configuration.nix
    ../../modules/nixos/comin.nix
  ];

  networking.hostName = "pi";

  # systemd checks in with the Pi's hardware watchdog; a Pi frozen this long resets.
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
    # Pinned: provision restores the SSH-out key with this owner.
    uid = 1000;
    extraGroups = ["wheel"];
    openssh.authorizedKeys.keyFiles = [../../keys/colin.pub];
  };
  # Login is SSH-key only, so there's no password to type for sudo.
  security.sudo.wheelNeedsPassword = false;

  # Joined by hand the first time (runbook 1b.5); no auth key in the config.
  services.tailscale.enable = true;

  nix.settings = {
    experimental-features = ["nix-command" "flakes"];
    # The Pi only orchestrates: build little here, one job at a time.
    max-jobs = 1;
    cores = 2;
  };
  nix.channel.enable = false;
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  # Fewer writes to the microSD: the journal stays small.
  services.journald.settings.Journal.SystemMaxUse = "200M";

  time.timeZone = "America/Chicago";

  # Metrics for Prometheus on the monitoring VM (monitoring-and-recovery D2),
  # including failed systemd units. Reachable over Tailscale only.
  services.prometheus.exporters.node = {
    enable = true;
    enabledCollectors = ["systemd"];
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [9100];

  environment.systemPackages = [pkgs.age pkgs.sops];

  # The release of the first install; never change it after.
  system.stateVersion = "26.11";
}
