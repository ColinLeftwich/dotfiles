# Monitoring: metrics, logs, alerts and dashboards for every machine.
{...}: {
  imports = [
    ../../modules/nixos/vm-base.nix
    ../../services/monitoring.nix
  ];

  networking.hostName = "monitoring";
  system.stateVersion = "26.11";
  nixpkgs.hostPlatform = "x86_64-linux";
}
