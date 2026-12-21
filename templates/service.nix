# Template for one homelab service: copy to services/<name>.nix and replace
# "example". One file per service; plain upstream NixOS options only, no custom
# options. The pattern is described in the docs repo (patterns.md). The
# machine file imports the VM base, modules/nixos/backup.nix and this file.
{...}: {
  # 1. The service itself, from its upstream NixOS module.
  #    services.example.enable = true;

  # 2. Its own Postgres, inside this VM only (data-and-backups D9).
  services.postgresql = {
    enable = true;
    ensureDatabases = ["example"];
    ensureUsers = [
      {
        name = "example";
        ensureDBOwnership = true;
      }
    ];
  };

  # 3. Backups (modules/nixos/backup.nix): its database and its files go to
  #    its own Garage bucket nightly; an empty machine restores before the
  #    service starts.
  services.postgresqlBackup.enable = true;
  services.postgresqlBackup.databases = ["example"];
  services.restic.backups.data.paths = ["/var/lib/example"];
  #  systemd.services.restore-on-empty.before = ["example.service"];
  #  systemd.services.example.requires = ["restore-on-empty.service"];

  # 4. No firewall ports: the service is reached through Tailscale Serve.
}
