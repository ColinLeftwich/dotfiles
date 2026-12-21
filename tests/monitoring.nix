# The monitoring VM end to end: Prometheus scrapes a VM, that VM's logs reach
# Loki through Alloy, an alert reaches the ntfy topic (build step 9's check),
# the Watchdog reaches the outside watcher, and Grafana sees both sources.
# Run: nix build .#checks.x86_64-linux.monitoring -L
{
  inputs,
  pkgs,
}: let
  common = import ./common.nix {inherit pkgs;};
  monitoringSecrets = common.secrets "monitoring" {
    tailscale.auth-key = "test";
    grafana = {
      admin-password = "test-grafana-password";
      secret-key = "test-grafana-secret-key";
    };
    garage.metrics-token = "test";
    healthchecks.url = "http://hc/ping/test";
  };
  vmSecrets = common.secrets "monitored-vm" {tailscale.auth-key = "test";};
in
  pkgs.testers.runNixOSTest {
    name = "monitoring";
    node.specialArgs = {inherit inputs;};
    nodes = {
      monitoring = {
        imports = [../modules/nixos/vm-base.nix ../services/monitoring.nix (common.node monitoringSecrets)];
        networking.hostName = "monitoring";
        # The test network stands in for the tailnet.
        networking.firewall.allowedTCPPorts = [3100];
        virtualisation.memorySize = 2048;
      };
      # Any server VM: scraped by Prometheus, ships its journal to Loki.
      syncthing = {
        imports = [../modules/nixos/vm-base.nix (common.node vmSecrets)];
        networking.hostName = "syncthing";
        networking.firewall.allowedTCPPorts = [9100];
      };
      # Stands in for Healthchecks.io: logs every request it gets.
      hc = {pkgs, ...}: {
        networking.firewall.allowedTCPPorts = [80];
        systemd.services.fake-healthchecks = {
          wantedBy = ["multi-user.target"];
          script = "${pkgs.python3}/bin/python3 -m http.server 80";
          serviceConfig.WorkingDirectory = "/tmp";
        };
      };
    };
    testScript = ''
      import json
      start_all()
      for unit in ["prometheus.service", "alertmanager.service", "loki.service", "grafana.service", "ntfy-sh.service"]:
          monitoring.wait_for_unit(unit)
      monitoring.wait_for_open_port(9090)
      monitoring.wait_for_open_port(3000)

      # The alert rules are loaded.
      monitoring.wait_until_succeeds("curl -sf localhost:9090/api/v1/rules | grep -q ServerDown")

      # Prometheus scrapes the VM's node_exporter, labelled as a server.
      syncthing.wait_for_unit("prometheus-node-exporter.service")
      monitoring.wait_until_succeeds(
          "curl -sfG localhost:9090/api/v1/query --data-urlencode 'query=up{instance=\"syncthing:9100\",role=\"server\"}' | grep -q '\"1\"'",
          timeout=180,
      )

      # The VM's logs reach Loki through Alloy, labelled with its host name.
      syncthing.wait_for_unit("alloy.service")
      syncthing.succeed("logger -t loki-test hello-loki")
      monitoring.wait_until_succeeds(
          "curl -sfG localhost:3100/loki/api/v1/query_range --data-urlencode 'query={host=\"syncthing\"} |= \"hello-loki\"' | grep -q hello-loki",
          timeout=180,
      )

      # An alert reaches the ntfy topic the phone subscribes to.
      alert = json.dumps([{"labels": {"alertname": "TestAlert", "instance": "syncthing", "severity": "critical"},
                           "annotations": {"summary": "test alert from the monitoring check"}}])
      monitoring.succeed(f"curl -sf -X POST -H 'Content-Type: application/json' -d '{alert}' localhost:9093/api/v2/alerts")
      monitoring.wait_until_succeeds("curl -sf 'localhost:8080/alerts/json?poll=1' | grep -q TestAlert", timeout=120)

      # The always-firing Watchdog reaches the outside watcher.
      hc.wait_for_unit("fake-healthchecks.service")
      hc.wait_until_succeeds("journalctl -u fake-healthchecks | grep -q 'POST /ping/test'", timeout=300)

      # Grafana: the admin login from sops works, and both sources are there.
      sources = monitoring.succeed("curl -sf -u colin:test-grafana-password localhost:3000/api/datasources")
      assert "Prometheus" in sources and "Loki" in sources, sources
      monitoring.fail("curl -sf -u colin:wrong localhost:3000/api/datasources")
    '';
  }
