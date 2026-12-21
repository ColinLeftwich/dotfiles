# The monitoring VM (monitoring-and-recovery D1, D2, D11, D12): Prometheus
# scrapes every machine, Alertmanager sends alerts to ntfy (self-hosted here)
# and its always-firing Watchdog to Healthchecks.io outside the homelab,
# Loki keeps the logs Alloy ships, and Grafana shows both.
{
  config,
  lib,
  pkgs,
  ...
}: let
  # Machines by role (D11): only servers alert when they go offline.
  servers = ["pi" "garage" "monitoring" "syncthing" "immich" "paperless" "calibre-web" "anki"];
  workstations = ["workstation" "framework"];

  nodeTargets = role: hosts: {
    targets = map (h: "${h}:9100") hosts;
    labels.role = role;
  };

  rules = {
    groups = [
      {
        name = "homelab";
        rules = [
          {
            # Always firing: Healthchecks.io alerts when it stops arriving (D4).
            alert = "Watchdog";
            expr = "vector(1)";
            labels.severity = "none";
            annotations.summary = "Alerting pipeline is alive";
          }
          {
            alert = "ServerDown";
            expr = ''up{role="server"} == 0'';
            "for" = "5m";
            labels.severity = "critical";
            annotations.summary = "{{ $labels.instance }} is down";
          }
          {
            alert = "SystemdUnitFailed";
            expr = ''node_systemd_unit_state{state="failed"} == 1'';
            "for" = "5m";
            labels.severity = "warning";
            annotations.summary = "{{ $labels.name }} failed on {{ $labels.instance }}";
          }
          {
            # Each service VM's last good backup (modules/nixos/backup.nix).
            alert = "BackupTooOld";
            expr = "time() - homelab_backup_last_success_timestamp_seconds > 36 * 3600";
            "for" = "1h";
            labels.severity = "critical";
            annotations.summary = "No good backup on {{ $labels.instance }} for over 36 hours";
          }
          {
            alert = "DiskAlmostFull";
            expr = ''node_filesystem_avail_bytes{fstype=~"ext4|vfat"} / node_filesystem_size_bytes < 0.10'';
            "for" = "15m";
            labels.severity = "warning";
            annotations.summary = "{{ $labels.mountpoint }} on {{ $labels.instance }} is over 90% full";
          }
        ];
      }
    ];
  };
in {
  sops.secrets = {
    "grafana/admin-password".owner = "grafana";
    "grafana/secret-key".owner = "grafana";
    "garage/metrics-token".owner = "prometheus";
    # The full ping URL from Healthchecks.io, e.g. https://hc-ping.com/<uuid>.
    "healthchecks/url" = {};
  };
  # Alertmanager runs as a dynamic user: systemd hands it the URL file.
  systemd.services.alertmanager.serviceConfig.LoadCredential = [
    "healthchecks-url:${config.sops.secrets."healthchecks/url".path}"
  ];

  services.prometheus = {
    enable = true;
    listenAddress = "127.0.0.1";
    retentionTime = "30d";
    # The Garage token file exists only at runtime (sops).
    checkConfig = "syntax-only";
    ruleFiles = [((pkgs.formats.yaml {}).generate "homelab-rules.yml" rules)];
    alertmanagers = [{static_configs = [{targets = ["127.0.0.1:9093"];}];}];
    scrapeConfigs = [
      {
        job_name = "node";
        static_configs = [(nodeTargets "server" servers) (nodeTargets "workstation" workstations)];
      }
      {
        job_name = "garage";
        authorization.credentials_file = config.sops.secrets."garage/metrics-token".path;
        static_configs = [
          {
            targets = ["garage:3903"];
            labels.role = "server";
          }
        ];
      }
    ];

    alertmanager = {
      enable = true;
      listenAddress = "127.0.0.1";
      configuration = {
        route = {
          receiver = "ntfy";
          group_by = ["alertname" "instance"];
          routes = [
            {
              matchers = [''alertname="Watchdog"''];
              receiver = "healthchecks";
              group_wait = "0s";
              repeat_interval = "1m";
            }
          ];
        };
        receivers = [
          {
            name = "ntfy";
            webhook_configs = [{url = "http://127.0.0.1:8080/alerts?template=alertmanager";}];
          }
          {
            name = "healthchecks";
            webhook_configs = [
              {
                url_file = "/run/credentials/alertmanager.service/healthchecks-url";
                send_resolved = false;
              }
            ];
          }
        ];
      };
    };
  };

  # ntfy, self-hosted (D12): the phone subscribes to the "alerts" topic over
  # Tailscale.
  services.ntfy-sh = {
    enable = true;
    settings = {
      # To set once the tailnet exists: the full MagicDNS name.
      base-url = "https://monitoring";
      # Plain HTTP on the tailnet for machines posting failures (Tailscale
      # encrypts it); the phone uses HTTPS through Tailscale Serve.
      listen-http = ":8080";
      behind-proxy = true;
    };
  };

  services.loki = {
    enable = true;
    configuration = {
      auth_enabled = false;
      server.http_listen_port = 3100;
      common = {
        path_prefix = "/var/lib/loki";
        replication_factor = 1;
        ring = {
          instance_addr = "127.0.0.1";
          kvstore.store = "inmemory";
        };
        storage.filesystem = {
          chunks_directory = "/var/lib/loki/chunks";
          rules_directory = "/var/lib/loki/rules";
        };
      };
      schema_config.configs = [
        {
          from = "2026-12-01";
          store = "tsdb";
          object_store = "filesystem";
          schema = "v13";
          index = {
            prefix = "index_";
            period = "24h";
          };
        }
      ];
      limits_config.retention_period = "720h";
      compactor = {
        working_directory = "/var/lib/loki/compactor";
        retention_enabled = true;
        delete_request_store = "filesystem";
      };
    };
  };

  services.grafana = {
    enable = true;
    settings = {
      server = {
        http_addr = "127.0.0.1";
        http_port = 3000;
      };
      security = {
        admin_user = "colin";
        admin_password = "$__file{${config.sops.secrets."grafana/admin-password".path}}";
        secret_key = "$__file{${config.sops.secrets."grafana/secret-key".path}}";
      };
      analytics.reporting_enabled = false;
    };
    provision.datasources.settings.datasources = [
      {
        name = "Prometheus";
        type = "prometheus";
        url = "http://127.0.0.1:9090";
        isDefault = true;
      }
      {
        name = "Loki";
        type = "loki";
        url = "http://127.0.0.1:3100";
      }
    ];
  };

  # HTTPS inside the tailnet through Tailscale Serve (networking D3):
  # Grafana on 443, ntfy on 8443. Retries until the machine has joined.
  systemd.services.tailscale-serve = {
    after = ["tailscaled.service" "tailscaled-autoconnect.service"];
    wants = ["tailscaled.service"];
    wantedBy = ["multi-user.target"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      Restart = "on-failure";
      RestartSec = "30s";
    };
    path = [config.services.tailscale.package];
    script = ''
      tailscale serve --bg --https=443 http://127.0.0.1:3000
      tailscale serve --bg --https=8443 http://127.0.0.1:8080
    '';
  };

  # Loki takes logs from every machine's Alloy.
  networking.firewall.interfaces.tailscale0.allowedTCPPorts = [3100 8080];
}
