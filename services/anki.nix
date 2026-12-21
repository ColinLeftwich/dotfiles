# Anki sync server: syncs flashcard decks in place of AnkiWeb
# (data-and-backups D7). Reached at https://anki.<tailnet> through Tailscale
# Serve; in Anki, set the sync server to that address.
{config, ...}: {
  sops.secrets."anki/colin-password" = {};

  services.anki-sync-server = {
    enable = true;
    address = "127.0.0.1";
    users = [
      {
        username = "colin";
        passwordFile = config.sops.secrets."anki/colin-password".path;
      }
    ];
  };

  # Backups (modules/nixos/backup.nix): the collections (SQLite, no Postgres).
  # A dynamic user's state lives under /var/lib/private.
  services.restic.backups.data.paths = ["/var/lib/private/anki-sync-server"];
  systemd.services = {
    restore-on-empty.before = ["anki-sync-server.service"];
    anki-sync-server.requires = ["restore-on-empty.service"];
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
      script = "tailscale serve --bg --https=443 http://127.0.0.1:${toString config.services.anki-sync-server.port}";
    };
  };
}
