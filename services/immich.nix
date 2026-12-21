# Immich: photos, uploaded automatically from the phone (data-and-backups D4).
# Its own Postgres; reached at https://immich.<tailnet> through Tailscale Serve.
{config, ...}: {
  services.immich = {
    enable = true;
    host = "127.0.0.1";
    port = 2283;
    mediaLocation = "/var/lib/immich";
    # Face and object search: off, it's the heaviest part of the homelab's RAM
    # (Colin, 2026-12-21).
    machine-learning.enable = false;
    settings = {
      server.externalDomain = "https://${config.networking.fqdn}";
      newVersionCheck.enabled = false;
      # The nightly pg_dump and restic run cover the database.
      backup.database.enabled = false;
    };
  };

  # Backups (modules/nixos/backup.nix): the database and the photo library.
  services.postgresqlBackup.enable = true;
  services.postgresqlBackup.databases = ["immich"];
  services.restic.backups.data.paths = [config.services.immich.mediaLocation];
  systemd.services = {
    restore-on-empty.before = ["immich-server.service"];
    immich-server.requires = ["restore-on-empty.service"];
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
      script = "tailscale serve --bg --https=443 http://127.0.0.1:${toString config.services.immich.port}";
    };
  };
}
