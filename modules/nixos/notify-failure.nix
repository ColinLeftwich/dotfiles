# notify-failure@<unit>: posts to the ntfy "alerts" topic on the monitoring
# VM when <unit> fails. Units opt in with onFailure = ["notify-failure@%n.service"].
{
  config,
  pkgs,
  ...
}: {
  systemd.services."notify-failure@" = {
    description = "Report the failure of %i to ntfy";
    serviceConfig.Type = "oneshot";
    scriptArgs = "%i";
    script = ''
      ${pkgs.curl}/bin/curl -fsS --retry 3 \
        -H "Title: ${config.networking.hostName}: $1 failed" \
        -H "Priority: high" -H "Tags: rotating_light" \
        -d "$(${pkgs.systemd}/bin/journalctl -u "$1" -n 20 --no-pager -o cat)" \
        http://monitoring:8080/alerts
    '';
  };
}
