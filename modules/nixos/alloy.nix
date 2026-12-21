# Logs to Loki on the monitoring VM: Grafana Alloy reads the systemd journal
# and pushes it over Tailscale (monitoring-and-recovery D2, D12). Every
# machine runs it.
{config, ...}: {
  services.alloy.enable = true;

  environment.etc."alloy/config.alloy".text = ''
    loki.relabel "journal" {
      forward_to = []

      rule {
        source_labels = ["__journal__systemd_unit"]
        target_label  = "unit"
      }

      rule {
        source_labels = ["__journal_priority_keyword"]
        target_label  = "level"
      }
    }

    loki.source.journal "journal" {
      forward_to    = [loki.write.monitoring.receiver]
      relabel_rules = loki.relabel.journal.rules
      labels        = {host = "${config.networking.hostName}"}
    }

    loki.write "monitoring" {
      endpoint {
        url = "http://monitoring:3100/loki/api/v1/push"
      }
    }
  '';
}
