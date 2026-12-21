# Metrics for Prometheus on the monitoring VM (monitoring-and-recovery D2),
# including failed systemd units. Reachable over Tailscale only. Every machine
# runs it: VMs, the Pi, the desktop and the laptop.
{
  services.prometheus.exporters.node = {
    enable = true;
    enabledCollectors = ["systemd" "textfile"];
    # Jobs drop their own metrics here (e.g. the last good backup).
    extraFlags = ["--collector.textfile.directory=/var/lib/node-exporter-textfile"];
  };
  systemd.tmpfiles.rules = ["d /var/lib/node-exporter-textfile 0755 root root -"];
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [9100];
}
