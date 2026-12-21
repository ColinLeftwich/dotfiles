# Paperless-ngx: scanned paper documents, OCR'd and searchable
# (data-and-backups D5). Its own Postgres; reached at
# https://paperless.<tailnet> through Tailscale Serve.
{
  config,
  pkgs,
  ...
}: let
  units = ["paperless-secret-key" "paperless-scheduler" "paperless-task-queue" "paperless-consumer" "paperless-web"];
in {
  sops.secrets."paperless/admin-password".owner = "paperless";

  services.paperless = {
    enable = true;
    address = "127.0.0.1";
    port = 28981;
    passwordFile = config.sops.secrets."paperless/admin-password".path;
    database.createLocally = true;
    settings = {
      PAPERLESS_ADMIN_USER = "colin";
      PAPERLESS_URL = "https://${config.networking.fqdn}";
      PAPERLESS_OCR_LANGUAGE = "eng";
      PAPERLESS_TIME_ZONE = config.time.timeZone;
    };
  };

  # Backups (modules/nixos/backup.nix): the database and everything under
  # /var/lib/paperless (documents, thumbnails, index, secret key).
  services.postgresqlBackup.enable = true;
  services.postgresqlBackup.databases = ["paperless"];
  services.restic.backups.data.paths = [config.services.paperless.dataDir];
  systemd.services =
    {
      restore-on-empty.before = map (u: "${u}.service") units;
      tailscale-serve = {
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
        script = "tailscale serve --bg --https=443 http://127.0.0.1:${toString config.services.paperless.port}";
      };
    }
    // builtins.listToAttrs (map (u: {
        name = u;
        value.requires = ["restore-on-empty.service"];
      })
      units);
}
