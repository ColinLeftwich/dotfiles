# Metrics for Prometheus on the monitoring VM (monitoring-and-recovery D2),
# including failed systemd units. Reachable over Tailscale only. Every machine
# runs it: VMs, the Pi, the desktop and the laptop.
{
  services.prometheus.exporters.node = {
    enable = true;
    enabledCollectors = ["systemd"];
  };
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [9100];
}
