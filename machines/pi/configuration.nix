{
  imports = [
    ./hardware-configuration.nix
    ../../modules/system/common.nix
    ../../modules/system/tailscale.nix
  ];

  networking.hostName = "pi";

  # Empty until the first login: run `passwd` right away. SSH only takes keys.
  users.users.colin.initialHashedPassword = "";

  # Fewer writes to the microSD card.
  services.journald.settings.Journal.SystemMaxUse = "200M";

  system.stateVersion = "26.11";
}
