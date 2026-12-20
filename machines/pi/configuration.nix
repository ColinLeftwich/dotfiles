# DRAFT, not wired into flake.nix. Notes are in the docs repo (explorations/pi5-controller.md).
#
# The deploy controller: a Raspberry Pi 5 on nixos-unstable (Pi 5 support isn't
# in a stable release yet). It only orchestrates; heavy builds happen elsewhere.
{pkgs, ...}: {
  imports = [./hardware-configuration.nix];

  networking.hostName = "pi";

  services.openssh = {
    enable = true;
    settings.PasswordAuthentication = false;
    settings.KbdInteractiveAuthentication = false;
    settings.PermitRootLogin = "no";
  };

  users.users.colin = {
    isNormalUser = true;
    extraGroups = ["wheel"];
    openssh.authorizedKeys.keyFiles = [../../colin.keys];
  };
  # Login is SSH-key only, so there's no password to type for sudo.
  security.sudo.wheelNeedsPassword = false;

  # Joined by hand the first time (runbook 1b.5); no auth key in the config.
  services.tailscale.enable = true;

  # smartctl for the old SSD, plus smartd to warn when it starts failing.
  environment.systemPackages = [pkgs.smartmontools];
  services.smartd.enable = true; # to verify: smartd sees the SSD through the USB adapter (may need "-d sat")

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

  time.timeZone = "America/Chicago";

  # The nixos-unstable release this was written against (lib/.version on 2026-12-19).
  system.stateVersion = "27.05"; # to verify: set to the release of the first install, then never change
}
